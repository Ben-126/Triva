//
//  VoiceReviewTests.swift
//  TrivaTests
//
//  Chantier 2.7, mission R (revue adverse de la voix). Chaque suite prouve un défaut trouvé à la revue
//  (test écrit rouge avant le correctif), ou verrouille une garantie vérifiée à la revue.
//  Aucun micro, aucun son : faux transcripteurs, faux synthétiseur, horloge manuelle.
//

import Foundation
import Synchronization
import Testing
@testable import Triva

/// Transcripteur dont l'arrêt propre ne termine JAMAIS le flux (finalisation du système bloquée) ;
/// seule l'annulation le termine.
actor StuckStopTranscriber: SpeechTranscribing {
    private var continuation: AsyncThrowingStream<DictationChunk, any Error>.Continuation?
    private(set) var stopCount = 0
    private(set) var cancelCount = 0

    func prepare(locale: Locale) async throws -> DictationReadiness { .ready }
    func installModel(progress: @escaping @Sendable (Double) -> Void) async throws {}

    func transcribe() async throws -> AsyncThrowingStream<DictationChunk, any Error> {
        let (stream, continuation) = AsyncThrowingStream<DictationChunk, any Error>.makeStream()
        self.continuation = continuation
        return stream
    }

    func emit(_ text: String, isFinal: Bool) {
        continuation?.yield(DictationChunk(text: text, isFinal: isFinal))
    }

    func stop() async { stopCount += 1 }

    func cancel() async {
        cancelCount += 1
        continuation?.finish()
    }
}

// MARK: - Défaut R1 : une fin de dictée qui ne vient jamais bloquait la fenêtre

@Suite("Revue voix : arrêt qui ne se termine pas")
@MainActor
struct VoiceReviewStuckFinishTests {

    private struct Fixture {
        let controller: DictationController
        let draft: SearchDraft
        let transcriber: StuckStopTranscriber
        let clock: ManualVoiceClock
    }

    private func make() -> Fixture {
        let draft = SearchDraft()
        let transcriber = StuckStopTranscriber()
        let clock = ManualVoiceClock()
        let controller = DictationController(
            draft: draft,
            transcriberFactory: { transcriber },
            microphone: StubMicrophonePermission(status: .authorized),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: VoiceCoordinator(playback: SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" })),
            now: { clock.now },
            sleep: { try await clock.sleep($0) },
            announce: { _ in }
        )
        return Fixture(controller: controller, draft: draft, transcriber: transcriber, clock: clock)
    }

    private func listening(_ f: Fixture, text: String) async {
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        await f.transcriber.emit(text, isFinal: false)
        await waitUntil("texte") { f.draft.text == text }
    }

    @Test("Le système ne finit jamais la finalisation : la dictée se coupe d'elle-même et garde le texte")
    func finishingHasADeadline() async {
        let f = make()
        await listening(f, text: "Quelle heure")
        f.controller.stop()
        #expect(f.controller.state == .finishing)
        // Une échéance attend la fin des derniers résultats ; sans elle, l'état restait « finishing » pour toujours,
        // le bouton « Arrêter la dictée » ne faisait plus rien et l'envoi restait désactivé.
        // L'ancienne surveillance est annulée de façon asynchrone : on avance l'horloge jusqu'à ce que l'échéance
        // (armée juste après) soit passée, sans dépendre de l'ordre exact des tâches.
        await waitUntil("retour au repos") {
            f.clock.advance(by: DictationController.finishingTimeout)
            return f.controller.state == .idle
        }
        #expect(f.draft.text == "Quelle heure")
        await waitUntil("micro coupé") { await f.transcriber.cancelCount == 1 }
    }

    @Test("Un second arrêt pendant la fin (arrière-plan de l'app puis de la scène) ne coupe pas la finalisation")
    func secondStopKeepsFinalizing() async {
        let f = make()
        await listening(f, text: "Météo")
        f.controller.stop()
        f.controller.stop()
        #expect(f.controller.state == .finishing)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await f.transcriber.cancelCount == 0)
        #expect(await f.transcriber.stopCount == 1)
        f.controller.cancel()
    }

    @Test("L'échéance est plus longue que le délai de finalisation du transcripteur système")
    func deadlineLongerThanFinalize() {
        #expect(DictationController.finishingTimeout > SystemSpeechTranscriber.finalizeTimeout)
    }
}

// MARK: - Défaut R2 : deux fenêtres pouvaient écouter en même temps

@Suite("Revue voix : deux fenêtres")
@MainActor
struct VoiceReviewTwoWindowsTests {

    /// Horloge manuelle jamais avancée : la fin automatique (2,5 s, 8 s) ne peut pas arrêter une fenêtre à la place
    /// de l'exclusion testée ici.
    private let clock = ManualVoiceClock()

    private func controller(_ transcriber: ScriptedSpeechTranscriber, draft: SearchDraft, coordinator: VoiceCoordinator) -> DictationController {
        let clock = clock
        return DictationController(
            draft: draft,
            transcriberFactory: { transcriber },
            microphone: StubMicrophonePermission(status: .authorized),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: coordinator,
            now: { clock.now },
            sleep: { try await clock.sleep($0) },
            announce: { _ in }
        )
    }

    @Test("Ouvrir le micro dans une fenêtre arrête la dictée de l'autre (le texte de la première est gardé)")
    func secondWindowStopsFirst() async {
        let coordinator = VoiceCoordinator(playback: SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" }))
        let draftA = SearchDraft()
        let transcriberA = ScriptedSpeechTranscriber(script: [.chunk("Fenêtre A", isFinal: false), .waitForStop])
        let transcriberB = ScriptedSpeechTranscriber(script: [.waitForStop])
        let windowA = controller(transcriberA, draft: draftA, coordinator: coordinator)
        let windowB = controller(transcriberB, draft: SearchDraft(), coordinator: coordinator)

        windowA.start()
        await waitUntil("A écoute") { draftA.text == "Fenêtre A" }
        windowB.start()
        await waitUntil("A arrêtée") { !windowA.state.isActive }
        await waitUntil("B écoute") { windowB.state.isListening }
        #expect(await transcriberA.stopCount == 1)
        #expect(await transcriberB.stopCount == 0)
        #expect(draftA.text == "Fenêtre A")
        windowB.cancel()
    }

    @Test("La fenêtre qui ouvre le micro ne s'arrête pas elle-même")
    func openerKeepsListening() async {
        let coordinator = VoiceCoordinator(playback: SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" }))
        let transcriber = ScriptedSpeechTranscriber(script: [.waitForStop])
        let window = controller(transcriber, draft: SearchDraft(), coordinator: coordinator)
        window.start()
        await waitUntil("écoute") { window.state.isListening }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(window.state.isListening)
        #expect(await transcriber.stopCount == 0)
        window.cancel()
    }
}

// MARK: - Défaut R3 : la session audio de l'app n'était jamais rendue (musique de l'utilisateur pas reprise)

@Suite("Revue voix : session audio partagée")
struct VoiceReviewAudioSessionTests {

    @Test("Une seule capture : la rendre demande de désactiver la session")
    func singleCaptureReleases() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        #expect(lease.release())
    }

    @Test("Deux captures (deux fenêtres) : seule la dernière rendue désactive la session")
    func lastCaptureReleases() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        lease.acquire()
        #expect(!lease.release())
        #expect(lease.release())
    }

    @Test("Rendre sans avoir pris ne désactive rien et ne descend pas sous zéro")
    func releaseWithoutAcquire() {
        let lease = DictationAudioSessionLease()
        #expect(!lease.release())
        lease.acquire()
        #expect(lease.release())
    }

    @Test("Arrêter ou annuler sans capture ouverte ne désactive jamais la session (une autre fenêtre peut écouter)")
    func noCaptureNoRelease() async {
        let calls = Mutex(0)
        let lease = DictationAudioSessionLease()
        let transcriber = SystemSpeechTranscriber(audioSessionLease: lease, releaseAudioSession: { calls.withLock { $0 += 1 } })
        await transcriber.stop()
        await transcriber.cancel()
        #expect(calls.withLock { $0 } == 0)
    }
}

// MARK: - Garantie verrouillée : la dictée ne peut pas déclencher l'envoi « Retour » du champ multiligne (AX)

@Suite("Revue voix : jamais d'envoi par la dictée")
struct VoiceReviewNoAutoSendTests {

    /// Morceaux qui pourraient ressembler à un Retour : saut de ligne seul, en fin, commande vocale « à la ligne ».
    static let scripts: [[DictationChunk]] = [
        [DictationChunk(text: "\n", isFinal: true)],
        [DictationChunk(text: "Bonjour\n", isFinal: false)],
        [DictationChunk(text: "Bonjour", isFinal: true), DictationChunk(text: "\n", isFinal: true)],
        [DictationChunk(text: "Bonjour\n", isFinal: true)],
        [DictationChunk(text: "Ligne un\nLigne deux\n", isFinal: false)],
    ]

    @Test("Aucune suite de morceaux dictés n'imite un Retour tapé (texte précédent + « \\n »)", arguments: scripts)
    func dictationNeverLooksLikeReturn(chunks: [DictationChunk]) {
        for base in ["", "Question", "Question "] {
            var merger = DictationDraftMerger(base: base)
            var previous = base
            for chunk in chunks {
                merger = merger.applying(chunk)
                #expect(ChatComposerPresentation.submittedText(old: previous, new: merger.text) == nil)
                previous = merger.text
            }
        }
    }
}
