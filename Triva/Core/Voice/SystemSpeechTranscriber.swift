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
import os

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
    /// Mission MV : `providerWithSession` a configuré la session audio de l'app pour cette dictée, micro ouvert ou non.
    /// Une dictée abandonnée avant l'ouverture du micro doit la rendre aussi.
    private var touchedAudioSession = false
    private let audioSessionLease: DictationAudioSessionLease
    private let releaseAudioSession: @Sendable () -> Void

    /// - Parameters:
    ///   - audioSessionLease: captures ouvertes dans toute l'app (une session audio partagée par toutes les fenêtres).
    ///   - releaseAudioSession: appelé quand la DERNIÈRE capture de l'app s'arrête, micro déjà coupé.
    init(
        audioSessionLease: DictationAudioSessionLease = .shared,
        releaseAudioSession: @escaping @Sendable () -> Void = { DictationAudioSession.release() }
    ) {
        self.audioSessionLease = audioSessionLease
        self.releaseAudioSession = releaseAudioSession
    }

    /// Filet de sécurité (revue R) : si le transcripteur disparaît avant `sessionDidEnd` (la tâche des résultats ne le
    /// retient que faiblement), sa capture est rendue quand même ; sinon le compteur de l'app resterait bloqué et la
    /// session audio ne serait plus jamais rendue. Non testable sans micro.
    deinit {
        if touchedAudioSession, audioSessionLease.endCapture(wasRunning: holdsAudioSession) { releaseAudioSession() }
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
            VoiceLog.logger.notice("Dictée : micro indisponible (code \((error as NSError).code, privacy: .public))")
            throw DictationFailure.from(error)
        }
        touchedAudioSession = true
        guard abortCounter == abortMark else {
            VoiceLog.logger.notice("Dictée : abandonnée avant l'ouverture du micro")
            releaseAudioSessionIfHeld()
            return Self.emptyStream()
        }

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
        Self.logMicrophoneOpened(provider.captureSession)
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
        VoiceLog.logger.notice("Dictée : arrêt demandé, micro coupé, finalisation")
        captureSession?.stopRunning()
        captureSession = nil
        provider = nil
        await Self.finalize(analyzer, timeout: Self.finalizeTimeout)
    }

    /// Coupe tout, sans attendre les derniers résultats. Le flux se termine sans erreur.
    func cancel() async {
        abortCounter += 1
        if analyzer != nil { VoiceLog.logger.notice("Dictée : annulée, micro coupé") }
        captureSession?.stopRunning()
        captureSession = nil
        provider = nil
        resultsTask?.cancel()
        continuation?.finish()
        let analyzer = self.analyzer
        resetSession()
        // W30 : la session n'est rendue qu'une fois l'analyseur arrêté. Avant, elle l'était pendant qu'il consommait
        // encore l'audio : le système pouvait refuser (`isBusy`) et rien ne réessayait, l'autre app n'était pas prévenue.
        // La part de CETTE dictée est prise avant l'attente : une nouvelle dictée peut démarrer pendant (acteur réentrant).
        let held = takeAudioSessionHold()
        await analyzer?.cancelAndFinishNow()
        endAudioSessionHold(held)
    }

    // MARK: - Interne

    private func sessionDidEnd(id: Int) {
        guard id == sessionID else { return }
        VoiceLog.logger.notice("Dictée : fin des résultats")
        captureSession?.stopRunning()
        resetSession()
        releaseAudioSessionIfHeld()
    }

    /// Micro déjà coupé (`stopRunning()` est synchrone) : la session audio de l'app est rendue si plus aucune capture
    /// n'est ouverte dans l'app (revue R ; mission MV : aussi après un abandon avant l'ouverture du micro).
    private func releaseAudioSessionIfHeld() {
        endAudioSessionHold(takeAudioSessionHold())
    }

    /// La part de la session audio que tient CETTE dictée, remise à zéro tout de suite : `nil` si elle n'en tient
    /// aucune, sinon « son micro était ouvert ».
    private func takeAudioSessionHold() -> Bool? {
        guard touchedAudioSession else { return nil }
        let wasRunning = holdsAudioSession
        touchedAudioSession = false
        holdsAudioSession = false
        return wasRunning
    }

    private func endAudioSessionHold(_ wasRunning: Bool?) {
        guard let wasRunning else { return }
        let isLast = audioSessionLease.endCapture(wasRunning: wasRunning)
        VoiceLog.logger.notice(
            "Dictée : session audio libérée par cette dictée (micro ouvert \(wasRunning, privacy: .public), dernière de l'app \(isLast, privacy: .public))"
        )
        if isLast { releaseAudioSession() }
    }

    /// Journal (mission MV) : réglages audio de la capture et de la session de l'app une fois le micro ouvert.
    private nonisolated static func logMicrophoneOpened(_ captureSession: AVCaptureSession) {
        #if os(iOS)
        VoiceLog.logger.notice("""
            Dictée : micro ouvert (réglage auto de la session \(captureSession.automaticallyConfiguresApplicationAudioSession, privacy: .public), \
            mélange demandé à la capture \(captureSession.configuresApplicationAudioSessionToMixWithOthers, privacy: .public))
            """)
        DictationAudioSession.logConfiguration(stage: "micro ouvert")
        #else
        VoiceLog.logger.notice("Dictée : micro ouvert")
        #endif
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
        // Journal : seulement des comptes, JAMAIS le texte reconnu.
        var count = 0
        var finals = 0
        do {
            for try await result in transcriber.results {
                count += 1
                if result.isFinal { finals += 1 }
                continuation.yield(DictationChunk(result.text, isFinal: result.isFinal))
            }
            VoiceLog.logger.notice("Dictée : \(count, privacy: .public) résultats reçus, dont \(finals, privacy: .public) définitifs")
            continuation.finish()
        } catch is CancellationError {
            VoiceLog.logger.notice("Dictée : résultats interrompus après \(count, privacy: .public) résultats")
            continuation.finish()
        } catch {
            VoiceLog.logger.notice("Dictée : erreur de reconnaissance (code \((error as NSError).code, privacy: .public))")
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
