//
//  DictationControllerTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : le contrôleur de dictée, avec un faux transcripteur, de fausses autorisations et une
//  horloge manuelle. Le texte arrive dans le brouillon ; JAMAIS d'envoi ; aucun test n'ouvre le micro.
//

import Foundation
import Testing
@testable import Triva

@Suite("Dictée : contrôleur")
@MainActor
struct DictationControllerTests {

    private struct Fixture {
        let controller: DictationController
        let draft: SearchDraft
        let transcriber: ScriptedSpeechTranscriber
        let microphone: StubMicrophonePermission
        let clock: ManualVoiceClock
        let announcements: Announcements
    }

    @MainActor
    final class Announcements {
        var messages: [String] = []
    }

    private func make(
        script: [DictationScript],
        base: String = "",
        microphone: StubMicrophonePermission = StubMicrophonePermission(status: .authorized),
        readiness: DictationReadiness = .ready,
        prepareFailure: DictationFailure? = nil,
        languages: [String] = ["fr-FR"],
        localeSupported: Bool = true,
        transcriber injected: (any SpeechTranscribing)? = nil,
        factory: (@MainActor () -> any SpeechTranscribing)? = nil
    ) -> Fixture {
        let draft = SearchDraft()
        draft.text = base
        let transcriber = ScriptedSpeechTranscriber(script: script, readiness: readiness, prepareFailure: prepareFailure)
        let clock = ManualVoiceClock()
        let announcements = Announcements()
        let controller = DictationController(
            draft: draft,
            transcriberFactory: factory ?? { injected ?? transcriber },
            microphone: microphone,
            localeResolver: DictationLocaleResolver(preferredLanguages: languages, lookup: { localeSupported ? $0 : nil }),
            coordinator: VoiceCoordinator(playback: SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" })),
            now: { clock.now },
            sleep: { try await clock.sleep($0) },
            announce: { announcements.messages.append($0) }
        )
        return Fixture(controller: controller, draft: draft, transcriber: transcriber, microphone: microphone, clock: clock, announcements: announcements)
    }

    // MARK: - Déroulement normal

    @Test("Le texte reconnu arrive dans le brouillon, le provisoire est remplacé, les finaux s'accumulent")
    func textFlowsIntoDraft() async {
        let f = make(script: [
            .chunk("Bon", isFinal: false), .chunk("Bonjour", isFinal: false), .chunk("Bonjour.", isFinal: true),
            .chunk("Comment", isFinal: false), .waitForStop, .chunk("Comment ça va ?", isFinal: true)
        ])
        f.controller.start()
        await waitUntil("provisoire") { f.draft.text == "Bonjour. Comment" }
        #expect(f.controller.state == .listening(partial: "Comment"))
        f.controller.stop()
        #expect(f.controller.state == .finishing)
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(f.draft.text == "Bonjour. Comment ça va ?")
    }

    @Test("Le texte déjà tapé est gardé, la dictée s'ajoute après")
    func keepsTypedText() async {
        let f = make(script: [.chunk("deux", isFinal: true), .waitForStop], base: "Un")
        f.controller.start()
        await waitUntil("texte") { f.draft.text == "Un deux" }
        f.controller.cancel()
    }

    @Test("Le brouillon est marqué « dicté » dès qu'il a reçu du texte dicté, pas avant")
    func marksDraftAsDictated() async {
        let f = make(script: [.waitForStop, .chunk("Salut", isFinal: true)], base: "Tapé")
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        #expect(!f.controller.draftWasDictated)
        f.controller.stop()
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(f.controller.draftWasDictated)
    }

    @Test("JAMAIS d'envoi : à la fin de la dictée le texte reste dans le champ, aucune réponse n'est demandée")
    func neverSends() async {
        let f = make(script: [.chunk("Une question", isFinal: true), .finish])
        f.controller.start()
        await waitUntil("fin") { f.draft.text == "Une question" && f.controller.state == .idle }
        #expect(f.draft.text == "Une question")
        #expect(f.controller.pendingSpokenQuestion == nil)
    }

    @Test("Annonce VoiceOver « Dictée terminée » seulement à la fin, jamais pendant l'écoute")
    func announcesOnlyAtTheEnd() async {
        let f = make(script: [.chunk("Salut", isFinal: false), .waitForStop])
        f.controller.start()
        await waitUntil("texte") { f.draft.text == "Salut" }
        #expect(f.announcements.messages.isEmpty)
        f.controller.stop()
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(f.announcements.messages == ["Dictée terminée"])
    }

    @Test("Le transcripteur reçoit la langue de l'appareil")
    func usesDeviceLanguage() async {
        let f = make(script: [.waitForStop], languages: ["es-ES", "fr-FR"])
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        #expect(await f.transcriber.preparedLocale?.identifier == "es-ES")
        f.controller.cancel()
    }

    // MARK: - Autorisation et modèle

    @Test("Micro jamais demandé : l'invite est demandée au premier toucher, puis la dictée démarre")
    func asksMicrophoneOnFirstUse() async {
        let microphone = StubMicrophonePermission(status: .notDetermined, answer: true)
        let f = make(script: [.waitForStop], microphone: microphone)
        #expect(microphone.requestCount == 0)
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        #expect(microphone.requestCount == 1)
        f.controller.cancel()
    }

    @Test("Micro refusé : message clair, rien n'est écouté")
    func microphoneDenied() async {
        let f = make(script: [.waitForStop], microphone: StubMicrophonePermission(status: .denied))
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.microphoneDenied))
        #expect(await f.transcriber.transcribeCount == 0)
    }

    @Test("Micro bloqué par le contrôle parental")
    func microphoneRestricted() async {
        let f = make(script: [.waitForStop], microphone: StubMicrophonePermission(status: .restricted))
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.microphoneRestricted))
    }

    @Test("Invite refusée par l'utilisateur : échec « micro refusé »")
    func promptDeclined() async {
        let f = make(script: [.waitForStop], microphone: StubMicrophonePermission(status: .notDetermined, answer: false))
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.microphoneDenied))
    }

    @Test("Langue non prise en charge : message dédié, aucune écoute")
    func localeUnsupported() async {
        let f = make(script: [.waitForStop], localeSupported: false)
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.localeUnsupported))
        #expect(await f.transcriber.transcribeCount == 0)
    }

    @Test("Modèle à télécharger : le modèle est installé puis l'écoute démarre")
    func installsModelFirst() async {
        let f = make(script: [.waitForStop], readiness: .modelDownloadRequired)
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        #expect(await f.transcriber.installCount == 1)
        f.controller.cancel()
    }

    @Test("Échec de préparation : l'erreur du transcripteur s'affiche")
    func prepareFailure() async {
        let f = make(script: [.waitForStop], prepareFailure: .modelDownloadFailed)
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.modelDownloadFailed))
    }

    @Test("Une erreur du flux en cours d'écoute garde le texte déjà reconnu")
    func streamFailureKeepsText() async {
        let f = make(script: [.chunk("Début", isFinal: true), .fail(.microphoneBusy)])
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.microphoneBusy))
        #expect(f.draft.text == "Début")
    }

    // MARK: - Arrêts

    @Test("Toucher « Arrêter » pendant la préparation annule tout, rien n'est écouté")
    func stopWhilePreparing() async {
        let f = make(script: [.waitForStop], microphone: StubMicrophonePermission(status: .authorized))
        f.controller.start()
        f.controller.stop()
        #expect(f.controller.state == .idle)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(f.controller.state == .idle)
        #expect(await f.transcriber.transcribeCount == 0)
    }

    @Test("Redémarrer après un arrêt précoce : l'ancienne tâche ne perturbe pas la nouvelle")
    func restartAfterEarlyStop() async {
        // Une fenêtre crée un NOUVEAU transcripteur à chaque démarrage (comme la vraie fabrique).
        let f = make(script: [], factory: { ScriptedSpeechTranscriber(script: [.waitForStop]) })
        f.controller.start()
        f.controller.stop()
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(f.controller.state.isListening)
        f.controller.cancel()
    }

    @Test("Un deuxième toucher sur « Dicter » pendant l'écoute ne lance pas une seconde dictée")
    func doubleStartIgnored() async {
        let f = make(script: [.waitForStop])
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        f.controller.start()
        #expect(f.controller.state.isListening)
        #expect(await f.transcriber.transcribeCount == 1)
        f.controller.cancel()
    }

    @Test("« Retour » pendant la dictée : l'arrête sans rien envoyer")
    func stopIfActive() async {
        let f = make(script: [.waitForStop])
        #expect(!f.controller.stopIfActive())
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        #expect(f.controller.stopIfActive())
        #expect(f.controller.state == .finishing)
        await waitUntil("fin") { f.controller.state == .idle }
    }

    @Test("cancel() coupe le micro et revient au repos en gardant le texte")
    func cancelKeepsText() async {
        let f = make(script: [.chunk("Garde", isFinal: true), .waitForStop])
        f.controller.start()
        await waitUntil("texte") { f.draft.text == "Garde" }
        f.controller.cancel()
        #expect(f.controller.state == .idle)
        #expect(f.draft.text == "Garde")
        await waitUntil("transcripteur coupé") { await f.transcriber.cancelCount == 1 }
    }

    // MARK: - Fin automatique

    @Test("2,5 s sans nouveau résultat une fois qu'il y a du texte : la dictée s'arrête et garde le texte")
    func silenceAfterSpeechStops() async {
        let f = make(script: [.chunk("Bonjour", isFinal: false), .waitForStop])
        f.controller.start()
        await waitUntil("texte") { f.draft.text == "Bonjour" }
        await waitUntil("surveillance") { f.clock.sleeperCount == 1 }
        f.clock.advance(by: .seconds(2))
        await Task.yield()
        #expect(f.controller.state.isListening)
        f.clock.advance(by: .milliseconds(500))
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(await f.transcriber.stopCount == 1)
        #expect(f.draft.text == "Bonjour")
    }

    @Test("Un nouveau résultat repousse l'arrêt automatique de 2,5 s")
    func newResultDelaysEndpoint() async {
        let manual = ManualSpeechTranscriber()
        let f = make(script: [], transcriber: manual)
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        await manual.emit("Un", isFinal: false)
        await waitUntil("texte") { f.draft.text == "Un" }
        await waitUntil("surveillance") { f.clock.sleeperCount == 1 }
        f.clock.advance(by: .seconds(2))
        await manual.emit("Un deux", isFinal: false)
        await waitUntil("texte 2") { f.draft.text == "Un deux" }
        f.clock.advance(by: .seconds(2))   // 4 s depuis le premier, 2 s depuis le dernier
        try? await Task.sleep(for: .milliseconds(50))
        #expect(f.controller.state.isListening)
        #expect(await manual.stopCount == 0)
        await waitUntil("surveillance relancée") { f.clock.sleeperCount == 1 }
        f.clock.advance(by: .milliseconds(500))
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(await manual.stopCount == 1)
        #expect(f.draft.text == "Un deux")
    }

    @Test("Le plafond de 60 s arrête une dictée qui n'en finit pas")
    func maxDurationStops() async {
        let manual = ManualSpeechTranscriber()
        let f = make(script: [], transcriber: manual)
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        // Un résultat toutes les 2 s : jamais 2,5 s de silence, mais à la 30e seconde de 2 s on atteint 60 s.
        for second in 1...30 {
            await manual.emit("mot \(second)", isFinal: false)
            await waitUntil("texte \(second)") { f.draft.text == "mot \(second)" }
            await waitUntil("surveillance") { f.clock.sleeperCount == 1 }
            #expect(f.controller.state.isListening)
            f.clock.advance(by: .seconds(2))
        }
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(await manual.stopCount == 1)
    }

    @Test("8 s sans aucune parole : « Je n'ai rien entendu. » et le micro est coupé")
    func noSpeechFails() async {
        let f = make(script: [.waitForStop])
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        await waitUntil("surveillance") { f.clock.sleeperCount == 1 }
        f.clock.advance(by: .seconds(8))
        await waitUntil("échec") { f.controller.state.failure != nil }
        #expect(f.controller.state == .failed(.noSpeechHeard))
        await waitUntil("micro coupé") { await f.transcriber.cancelCount + f.transcriber.stopCount >= 1 }
    }

    // MARK: - Brouillon dicté, retouches

    @Test("Vider le brouillon le remet à « tapé »")
    func clearingResetsDictatedFlag() async {
        let f = make(script: [.chunk("Salut", isFinal: true), .finish])
        f.controller.start()
        await waitUntil("fin") { f.draft.text == "Salut" && f.controller.state == .idle }
        #expect(f.controller.draftWasDictated)
        f.controller.draftTextDidChange("")
        #expect(!f.controller.draftWasDictated)
    }

    @Test("Retoucher le brouillon dicté le laisse « dicté »")
    func editingKeepsDictatedFlag() async {
        let f = make(script: [.chunk("Salut", isFinal: true), .finish])
        f.controller.start()
        await waitUntil("fin") { f.draft.text == "Salut" && f.controller.state == .idle }
        f.controller.draftTextDidChange("Salut toi")
        #expect(f.controller.draftWasDictated)
    }

    @Test("L'utilisateur retouche pendant l'écoute : la fusion repart de son texte, sans doublon du provisoire")
    func editDuringDictation() async {
        let f = make(script: [
            .chunk("bonjour", isFinal: true), .chunk("tout le monde", isFinal: false), .waitForStop,
            .chunk("tout le monde ici", isFinal: false), .chunk("tout le monde ici.", isFinal: true)
        ], base: "Alors")
        f.controller.start()
        await waitUntil("provisoire") { f.draft.text == "Alors bonjour tout le monde" }
        f.draft.text = "Alors, bonjour tout le monde"   // retouche au clavier AVANT le provisoire
        f.controller.stop()
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(f.draft.text == "Alors, bonjour tout le monde ici.")
    }

    @Test("Champ vidé pendant l'écoute : la dictée repart de zéro, sans replacer l'ancien texte")
    func clearDuringDictation() async {
        let f = make(script: [
            .chunk("un", isFinal: true), .waitForStop, .chunk("deux", isFinal: true)
        ])
        f.controller.start()
        await waitUntil("texte") { f.draft.text == "un" }
        f.draft.text = ""
        f.controller.stop()
        await waitUntil("fin") { f.controller.state == .idle }
        #expect(f.draft.text == "deux")
    }

    @Test("Une erreur affichée disparaît quand l'utilisateur retouche le texte, pas quand le contrôleur l'écrit")
    func failureDismissedByUserEdit() async {
        let f = make(script: [.chunk("Un", isFinal: true), .fail(.microphoneBusy)])
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        f.controller.draftTextDidChange("Un")        // écho de notre propre écriture
        #expect(f.controller.state.failure != nil)
        f.controller.draftTextDidChange("Un deux")   // frappe de l'utilisateur
        #expect(f.controller.state == .idle)
    }

    @Test("Relancer la dictée efface l'erreur précédente")
    func restartClearsFailure() async {
        let f = make(script: [.waitForStop], microphone: StubMicrophonePermission(status: .denied))
        f.controller.start()
        await waitUntil("échec") { f.controller.state.failure != nil }
        f.controller.start()
        #expect(f.controller.state == .requestingPermission)
    }

    // MARK: - Envoi : lien avec la lecture automatique

    @Test("Un envoi de question dictée mémorise la réponse à lire ; un envoi tapé non")
    func sendTicketTagsDictatedAnswer() async {
        let f = make(script: [.chunk("Salut", isFinal: true), .finish])
        f.controller.start()
        await waitUntil("fin") { f.draft.text == "Salut" && f.controller.state == .idle }
        let answerID = UUID()
        let ticket = f.controller.beginSend(lastMessageID: nil)
        f.controller.endSend(ticket, lastMessageID: answerID, lastIsAssistant: true)
        #expect(f.controller.pendingSpokenQuestion == answerID)
        #expect(!f.controller.draftWasDictated)

        let typed = f.controller.beginSend(lastMessageID: answerID)
        f.controller.endSend(typed, lastMessageID: UUID(), lastIsAssistant: true)
        #expect(f.controller.pendingSpokenQuestion == nil)
    }

    @Test("Envoi ignoré (aucun nouveau message) : rien n'est mémorisé et le brouillon reste « dicté »")
    func ignoredSendTagsNothing() async {
        let f = make(script: [.chunk("Salut", isFinal: true), .finish])
        f.controller.start()
        await waitUntil("fin") { f.draft.text == "Salut" && f.controller.state == .idle }
        let previous = UUID()
        let ticket = f.controller.beginSend(lastMessageID: previous)
        f.controller.endSend(ticket, lastMessageID: previous, lastIsAssistant: true)
        #expect(f.controller.pendingSpokenQuestion == nil)
        #expect(f.controller.draftWasDictated)
    }

    @Test("clearPendingSpokenQuestion oublie la réponse en attente")
    func clearPending() async {
        let f = make(script: [.finish])
        let ticket = DictationController.SendTicket(wasDictated: true, lastMessageID: nil)
        f.controller.endSend(ticket, lastMessageID: UUID(), lastIsAssistant: true)
        #expect(f.controller.pendingSpokenQuestion != nil)
        f.controller.clearPendingSpokenQuestion()
        #expect(f.controller.pendingSpokenQuestion == nil)
    }

    @Test("Démarrage depuis le système (bouton Action, Siri) : même chemin que le bouton")
    func startFromSystem() async {
        let f = make(script: [.waitForStop])
        f.controller.startFromSystem()
        await waitUntil("écoute") { f.controller.state.isListening }
        f.controller.cancel()
    }

    @Test("tearDown() coupe tout, même en pleine écoute")
    func tearDownCancels() async {
        let f = make(script: [.waitForStop])
        f.controller.start()
        await waitUntil("écoute") { f.controller.state.isListening }
        f.controller.tearDown()
        #expect(f.controller.state == .idle)
        await waitUntil("transcripteur coupé") { await f.transcriber.cancelCount == 1 }
    }
}
