//
//  VoiceExclusionTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C), spec §2 : ouvrir le micro coupe la lecture ; lancer une lecture arrête la dictée ;
//  l'arrière-plan met la lecture en pause et arrête la dictée. Règle pure, puis le coordinateur avec un faux synthétiseur.
//

import Foundation
import Testing
@testable import Triva

@Suite("Voix : règle d'exclusion")
struct VoiceExclusionTests {
    // Revue R : la règle arrête aussi la dictée des AUTRES fenêtres (deux captures écoutaient la même voix).
    @Test("Le micro qui s'ouvre arrête la lecture et la dictée des autres fenêtres")
    func microphoneStopsPlayback() {
        #expect(VoiceExclusion.actions(for: .microphoneOpening) == [.stopPlayback, .stopOtherDictations])
    }

    @Test("Une lecture qui démarre arrête la dictée")
    func playbackStopsDictation() {
        #expect(VoiceExclusion.actions(for: .playbackStarted) == [.stopDictation])
    }

    @Test("L'arrière-plan met la lecture en pause (elle ne s'arrête pas) et arrête la dictée")
    func backgroundPausesAndStops() {
        #expect(VoiceExclusion.actions(for: .sceneEnteredBackground) == [.pausePlayback, .stopDictation])
    }
}

@Suite("Voix : coordinateur")
@MainActor
struct VoiceCoordinatorTests {
    private let answer = UUID()

    private func make() -> (VoiceCoordinator, SpeechPlaybackCenter, FakeSpeechSynthesizer) {
        let synthesizer = FakeSpeechSynthesizer()
        let playback = SpeechPlaybackCenter(synthesizer: synthesizer, languageResolver: { _ in "fr-FR" })
        return (VoiceCoordinator(playback: playback), playback, synthesizer)
    }

    private func makeController(coordinator: VoiceCoordinator, script: [DictationScript] = [.waitForStop]) -> (DictationController, ScriptedSpeechTranscriber) {
        let transcriber = ScriptedSpeechTranscriber(script: script)
        let controller = DictationController(
            draft: SearchDraft(),
            transcriberFactory: { transcriber },
            microphone: StubMicrophonePermission(status: .authorized),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: coordinator,
            announce: { _ in }
        )
        return (controller, transcriber)
    }

    @Test("Ouvrir le micro coupe la lecture en cours")
    func microphoneOpeningStopsPlayback() {
        let (coordinator, playback, synthesizer) = make()
        playback.play(answerID: answer, utterances: ["Bonjour."])
        coordinator.microphoneWillOpen()
        #expect(playback.current == nil)
        #expect(synthesizer.stopCalls == 1)
    }

    @Test("Ouvrir le micro sans lecture ne fait rien")
    func microphoneOpeningWithoutPlayback() {
        let (coordinator, _, synthesizer) = make()
        coordinator.microphoneWillOpen()
        #expect(synthesizer.stopCalls == 0)
    }

    @Test("Démarrer la dictée coupe la lecture")
    func startingDictationStopsPlayback() async {
        let (coordinator, playback, _) = make()
        let (controller, _) = makeController(coordinator: coordinator)
        playback.play(answerID: answer, utterances: ["Bonjour."])
        controller.start()
        #expect(playback.current == nil)
        controller.cancel()
    }

    @Test("Une lecture lancée pendant l'écoute arrête la dictée (lecture lancée par un bouton, sans passer par le contrôleur)")
    func playbackStopsRunningDictation() async {
        let (coordinator, playback, _) = make()
        let (controller, transcriber) = makeController(coordinator: coordinator)
        controller.start()
        await waitUntil("écoute") { controller.state.isListening }
        playback.play(answerID: answer, utterances: ["Une réponse."])
        await waitUntil("dictée arrêtée") { !controller.state.isActive }
        #expect(await transcriber.stopCount == 1)
        // La lecture, elle, continue.
        #expect(playback.state(for: answer) == .speaking)
    }

    @Test("Le passage à « nil » de la lecture (arrêt) n'arrête pas une dictée qui vient de commencer")
    func playbackEndingDoesNotStopDictation() async {
        let (coordinator, playback, _) = make()
        let (controller, _) = makeController(coordinator: coordinator)
        playback.play(answerID: answer, utterances: ["Une réponse."])
        await Task.yield()
        controller.start()   // coupe la lecture : current -> nil
        await waitUntil("écoute") { controller.state.isListening }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(controller.state.isListening)
        controller.cancel()
    }

    @Test("Arrière-plan : lecture en pause, dictée arrêtée en gardant le texte")
    func backgroundPausesPlaybackAndStopsDictation() async {
        let (coordinator, playback, synthesizer) = make()
        let draft = SearchDraft()
        let transcriber = ScriptedSpeechTranscriber(script: [.chunk("Bonjour", isFinal: false), .waitForStop, .chunk("Bonjour.", isFinal: true)])
        let controller = DictationController(
            draft: draft, transcriberFactory: { transcriber },
            microphone: StubMicrophonePermission(status: .authorized),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: coordinator, announce: { _ in }
        )
        controller.start()
        await waitUntil("texte reconnu") { draft.text == "Bonjour" }
        coordinator.sceneEnteredBackground(for: controller)
        await waitUntil("dictée finie") { controller.state == .idle }
        #expect(draft.text == "Bonjour.")
        // Aucune lecture n'était en cours : pause sans effet, sans plantage.
        #expect(synthesizer.pauseCalls == 0)
        playback.play(answerID: answer, utterances: ["Lecture."])
        coordinator.sceneEnteredBackground(for: controller)
        #expect(playback.state(for: answer) == .paused)
        #expect(synthesizer.pauseCalls == 1)
    }

    // MARK: - Arrière-plan de l'APPLICATION (indépendant de ChatView)

    @Test("L'app passe en arrière-plan : la lecture se met en pause, même sans ChatView montée ni dictée")
    func applicationBackgroundPausesPlayback() {
        let name = Notification.Name("test.voice.didEnterBackground")
        let center = NotificationCenter()
        let synthesizer = FakeSpeechSynthesizer()
        let playback = SpeechPlaybackCenter(synthesizer: synthesizer, languageResolver: { _ in "fr-FR" })
        let coordinator = VoiceCoordinator(playback: playback, notificationCenter: center, backgroundNotification: name)
        _ = coordinator
        playback.play(answerID: answer, utterances: ["Lecture."])
        center.post(name: name, object: nil)
        #expect(playback.state(for: answer) == .paused)
        #expect(synthesizer.pauseCalls == 1)
    }

    @Test("Arrière-plan de l'app : une dictée en cours est arrêtée en gardant le texte")
    func applicationBackgroundStopsDictation() async {
        let name = Notification.Name("test.voice.didEnterBackground2")
        let center = NotificationCenter()
        let playback = SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" })
        let coordinator = VoiceCoordinator(playback: playback, notificationCenter: center, backgroundNotification: name)
        let draft = SearchDraft()
        let transcriber = ScriptedSpeechTranscriber(script: [.chunk("Salut", isFinal: false), .waitForStop])
        let controller = DictationController(
            draft: draft, transcriberFactory: { transcriber },
            microphone: StubMicrophonePermission(status: .authorized),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: coordinator, announce: { _ in }
        )
        controller.start()
        await waitUntil("texte") { draft.text == "Salut" }
        center.post(name: name, object: nil)
        await waitUntil("dictée finie") { controller.state == .idle }
        #expect(draft.text == "Salut")
        #expect(await transcriber.stopCount == 1)
    }

    @Test("Sans notification d'arrière-plan (Mac), rien n'est suspendu")
    func noBackgroundNotificationOnMac() {
        let center = NotificationCenter()
        let synthesizer = FakeSpeechSynthesizer()
        let playback = SpeechPlaybackCenter(synthesizer: synthesizer, languageResolver: { _ in "fr-FR" })
        _ = VoiceCoordinator(playback: playback, notificationCenter: center, backgroundNotification: nil)
        playback.play(answerID: answer, utterances: ["Lecture."])
        center.post(name: Notification.Name("anything"), object: nil)
        #expect(playback.state(for: answer) == .speaking)
    }
}
