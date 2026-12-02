//
//  SystemSpeechTranscriber.swift
//  Triva
//
//  Spec 2.7 (voix), §2 et §3 : reconnaissance vocale SUR L'APPAREIL, avec `SpeechAnalyzer` +
//  `DictationTranscriber` et, nouveauté d'OS 27, `CaptureInputSequenceProvider` (le micro sans
//  `AVAudioEngine`). `SFSpeechRecognizer` est interdit dans Triva (serveurs Apple).
//
//  Un acteur : tout le travail (création de la session de capture, lecture des résultats) se fait
//  hors du main actor. AUCUN test n'ouvre le vrai micro (invite TCC) : la vraie dictée est un essai
//  manuel de Ben (spec §7). Aucun audio n'est écrit sur disque, aucun texte dicté n'est journalisé.
//

import Foundation
import AVFoundation
import Speech

actor SystemSpeechTranscriber: SpeechTranscribing {

    /// « about a minute » : c'est la source des 60 s de `DictationEndpointPolicy.maxDuration`.
    nonisolated static let preset = DictationTranscriber.Preset.progressiveShortDictation

    /// Délai maximal accordé à la finalisation avant de couper net (voir `stop()`).
    nonisolated static let finalizeTimeout: Duration = .seconds(3)

    private var transcriber: DictationTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var provider: CaptureInputSequenceProvider?
    private var captureSession: AVCaptureSession?
    private var resultsTask: Task<Void, Never>?
    private var continuation: AsyncThrowingStream<DictationChunk, any Error>.Continuation?
    private var isStopping = false

    /// Identifie la session en cours : un rappel tardif d'une ancienne session ne touche pas la nouvelle.
    private var sessionID = 0
    /// Incrémenté par `stop()` et `cancel()` : une demande d'écoute encore en cours de démarrage s'abandonne.
    private var abortCounter = 0

    /// Revue R : la capture de CETTE session compte dans `audioSessionLease` (rendue une seule fois).
    private var holdsAudioSession = false
    private let audioSessionLease: DictationAudioSessionLease
    private let releaseAudioSession: @Sendable () -> Void

    /// - Parameters:
    ///   - audioSessionLease: captures ouvertes dans toute l'app (une session audio partagée par toutes les fenêtres).
    ///   - releaseAudioSession: appelé quand la DERNIÈRE capture de l'app s'arrête, micro déjà coupé.
    init(
        audioSessionLease: DictationAudioSessionLease = .shared,
        releaseAudioSession: @escaping @Sendable () -> Void = { DictationAudioSession.deactivate() }
    ) {
        self.audioSessionLease = audioSessionLease
        self.releaseAudioSession = releaseAudioSession
    }

    /// Filet de sécurité (revue R) : si le transcripteur disparaît avant `sessionDidEnd` (la tâche des résultats ne le
    /// retient que faiblement), sa capture est rendue quand même ; sinon le compteur de l'app resterait bloqué et la
    /// session audio ne serait plus jamais rendue. Non testable sans micro.
    deinit {
        if holdsAudioSession, audioSessionLease.release() { releaseAudioSession() }
    }

    // MARK: - Préparation

    func prepare(locale: Locale) async throws -> DictationReadiness {
        let transcriber = DictationTranscriber(locale: locale, preset: Self.preset)
        switch await AssetInventory.status(forModules: [transcriber]) {
        case .installed:
            self.transcriber = transcriber
            return .ready
        case .supported, .downloading:
            self.transcriber = transcriber
            return .modelDownloadRequired
        case .unsupported:
            throw DictationFailure.localeUnsupported
        @unknown default:
            throw DictationFailure.unknown
        }
    }

    func installModel(progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let transcriber else { throw DictationFailure.unknown }
        do {
            // La réservation de la locale se fait toute seule (doc AssetInventory, « Install assets »).
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
                progress(1)
                return
            }
            let monitor = Task {
                while !Task.isCancelled {
                    progress(request.progress.fractionCompleted)
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
            defer { monitor.cancel() }
            try await request.downloadAndInstall()
            progress(1)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DictationFailure.fromDownload(error)
        }
    }

    // MARK: - Écoute

    func transcribe() async throws -> AsyncThrowingStream<DictationChunk, any Error> {
        guard let transcriber else { throw DictationFailure.unknown }
        guard analyzer == nil else { throw DictationFailure.anotherDictationRunning }
        let abortMark = abortCounter

        let provider: CaptureInputSequenceProvider
        do {
            provider = try await Self.makeProvider(modules: [transcriber])
        } catch {
            throw DictationFailure.from(error)
        }
        guard abortCounter == abortMark else { return Self.emptyStream() }

        sessionID += 1
        let id = sessionID
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: DictationChunk.self, throwing: (any Error).self)
        self.analyzer = analyzer
        self.provider = provider
        self.captureSession = provider.captureSession
        self.continuation = continuation
        self.isStopping = false
        resultsTask = Task { [weak self] in
            await Self.forwardResults(of: transcriber, to: continuation)
            await self?.sessionDidEnd(id: id)
        }

        do {
            try await analyzer.start(inputSequence: provider.analyzerInputs)
        } catch {
            await cancel()
            throw DictationFailure.from(error)
        }
        guard abortCounter == abortMark else {
            await cancel()
            return Self.emptyStream()
        }
        // L'analyseur consomme déjà : on ouvre le micro maintenant.
        holdsAudioSession = true
        audioSessionLease.acquire()
        provider.captureSession.startRunning()
        return stream
    }

    // MARK: - Arrêt

    /// Arrêt propre. Ordre voulu : (1) couper le micro, (2) lâcher le fournisseur (la doc dit que
    /// `analyzerInputs` ne se termine que lorsque la sortie audio est libérée : finaliser avec la capture
    /// encore ouverte pourrait attendre indéfiniment), (3) finaliser, avec un délai maximal puis arrêt net.
    /// NON VÉRIFIÉ sur appareil (essai manuel de Ben).
    func stop() async {
        abortCounter += 1
        guard let analyzer, !isStopping else { return }
        isStopping = true
        captureSession?.stopRunning()
        captureSession = nil
        provider = nil
        await Self.finalize(analyzer, timeout: Self.finalizeTimeout)
    }

    /// Coupe tout, sans attendre les derniers résultats. Le flux se termine sans erreur.
    func cancel() async {
        abortCounter += 1
        captureSession?.stopRunning()
        captureSession = nil
        provider = nil
        resultsTask?.cancel()
        continuation?.finish()
        let analyzer = self.analyzer
        resetSession()
        releaseAudioSessionIfHeld()
        await analyzer?.cancelAndFinishNow()
    }

    // MARK: - Interne

    private func sessionDidEnd(id: Int) {
        guard id == sessionID else { return }
        captureSession?.stopRunning()
        resetSession()
        releaseAudioSessionIfHeld()
    }

    /// Micro déjà coupé (`stopRunning()` est synchrone) : la session audio de l'app est rendue si c'était la dernière
    /// capture de l'app (revue R : la musique de l'utilisateur reprend).
    private func releaseAudioSessionIfHeld() {
        guard holdsAudioSession else { return }
        holdsAudioSession = false
        if audioSessionLease.release() { releaseAudioSession() }
    }

    private func resetSession() {
        analyzer = nil
        provider = nil
        captureSession = nil
        resultsTask = nil
        continuation = nil
        isStopping = false
    }

    private nonisolated static func emptyStream() -> AsyncThrowingStream<DictationChunk, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    /// Crée la session de capture (la doc demande de le faire en tâche de fond ; l'acteur n'est pas le
    /// main actor). Sur iOS, cet appel reconfigure l'`AVAudioSession` de l'app : la lecture à voix haute
    /// a sa propre session (`usesApplicationAudioSession = false`, mission B).
    private nonisolated static func makeProvider(modules: [any SpeechModule]) async throws -> CaptureInputSequenceProvider {
        guard let device = AVCaptureDevice.default(.microphone, for: .audio, position: .unspecified) else {
            throw DictationFailure.microphoneUnavailable
        }
        return try await CaptureInputSequenceProvider.providerWithSession(from: device, compatibleWith: modules)
    }

    private nonisolated static func forwardResults(
        of transcriber: DictationTranscriber,
        to continuation: AsyncThrowingStream<DictationChunk, any Error>.Continuation
    ) async {
        do {
            for try await result in transcriber.results {
                continuation.yield(DictationChunk(result.text, isFinal: result.isFinal))
            }
            continuation.finish()
        } catch is CancellationError {
            continuation.finish()
        } catch {
            continuation.finish(throwing: DictationFailure.from(error))
        }
    }

    /// Finalise, ou coupe net si ça traîne ou échoue.
    private nonisolated static func finalize(_ analyzer: SpeechAnalyzer, timeout: Duration) async {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask { (try? await analyzer.finalizeAndFinishThroughEndOfInput()) != nil }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return false
            }
            let finalized = await group.next() ?? false
            if !finalized { await analyzer.cancelAndFinishNow() }
            group.cancelAll()
        }
    }
}
