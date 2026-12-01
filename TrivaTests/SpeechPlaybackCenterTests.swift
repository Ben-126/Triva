//
//  SpeechPlaybackCenterTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : le centre de lecture. UNE seule lecture dans toute l'app, pause/reprise/arrêt,
//  remplacement d'une lecture par une autre, événements tardifs d'une lecture précédente ignorés.
//  Faux synthétiseur : aucun son n'est jamais produit par un test.
//

import Foundation
import Testing
@testable import Triva

@MainActor
final class FakeSpeechSynthesizer: SpeechSynthesizing {
    var onEvent: ((SpeechSynthesisEvent) -> Void)?
    private(set) var requests: [SpeechRequest] = []
    private(set) var pauseCalls = 0
    private(set) var resumeCalls = 0
    private(set) var stopCalls = 0
    var pauseSucceeds = true
    var resumeSucceeds = true

    func speak(_ request: SpeechRequest) { requests.append(request) }
    func pause() -> Bool { pauseCalls += 1; return pauseSucceeds }
    func resume() -> Bool { resumeCalls += 1; return resumeSucceeds }
    func stop() { stopCalls += 1 }

    func emit(_ event: SpeechSynthesisEvent) { onEvent?(event) }
}

@Suite("Centre de lecture")
@MainActor
struct SpeechPlaybackCenterTests {
    private let answerA = UUID()
    private let answerB = UUID()

    private func makeCenter(
        synthesizer: FakeSpeechSynthesizer = FakeSpeechSynthesizer(),
        languageResolver: @escaping (String) -> String = { _ in "fr-FR" }
    ) -> (SpeechPlaybackCenter, FakeSpeechSynthesizer) {
        let center = SpeechPlaybackCenter(synthesizer: synthesizer, languageResolver: languageResolver)
        return (center, synthesizer)
    }

    // MARK: - Démarrage

    @Test("Au départ, rien n'est lu")
    func startsIdle() {
        let (center, synthesizer) = makeCenter()
        #expect(center.current == nil)
        #expect(center.state(for: answerA) == nil)
        #expect(synthesizer.requests.isEmpty)
    }

    @Test("Lancer une lecture : la réponse est « en lecture » et le synthétiseur reçoit les énoncés")
    func playStartsSpeaking() {
        let (center, synthesizer) = makeCenter()
        let started = center.play(answerID: answerA, utterances: ["Un.", "Deux."])
        #expect(started)
        #expect(center.current == SpeechPlaybackCenter.PlaybackItem(answerID: answerA, state: .speaking))
        #expect(center.state(for: answerA) == .speaking)
        #expect(center.state(for: answerB) == nil)
        #expect(synthesizer.requests.count == 1)
        #expect(synthesizer.requests[0].utterances == ["Un.", "Deux."])
    }

    @Test("La langue vient du résolveur, calculée sur tout le texte lu")
    func languageComesFromResolver() {
        var seenText: String?
        let (center, synthesizer) = makeCenter { text in
            seenText = text
            return "en"
        }
        center.play(answerID: answerA, utterances: ["Hello there.", "Second paragraph."])
        #expect(synthesizer.requests[0].languageCode == "en")
        #expect(seenText == "Hello there.\n\nSecond paragraph.")
    }

    @Test("Lire une réponse à partir de son TL;DR et de son corps")
    func playFromTldrAndBody() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, tldr: "En bref.", body: "Corps[1].\n\n## Suite")
        #expect(synthesizer.requests[0].utterances == ["En bref.", "Corps.", "Suite"])
    }

    @Test("Rien à lire : aucune lecture, et la lecture en cours n'est pas touchée")
    func emptyUtterancesDoNothing() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["Un."])
        let started = center.play(answerID: answerB, utterances: [])
        #expect(!started)
        #expect(center.current?.answerID == answerA)
        #expect(synthesizer.requests.count == 1)
        #expect(synthesizer.stopCalls == 0)
        #expect(!center.play(answerID: answerB, tldr: nil, body: "  "))
    }

    // MARK: - Une seule lecture

    @Test("Lancer une autre réponse arrête la première")
    func playReplacesCurrent() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.play(answerID: answerB, utterances: ["B."])
        #expect(synthesizer.stopCalls == 1)
        #expect(synthesizer.requests.count == 2)
        #expect(center.current == SpeechPlaybackCenter.PlaybackItem(answerID: answerB, state: .speaking))
        #expect(center.state(for: answerA) == nil)
    }

    @Test("Chaque lecture a son propre identifiant")
    func playbackIDsDiffer() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.play(answerID: answerA, utterances: ["A."])
        #expect(synthesizer.requests[0].playbackID != synthesizer.requests[1].playbackID)
    }

    @Test("Lecture mise en pause puis remplacée : la nouvelle lecture démarre « en lecture »")
    func replacingAPausedPlayback() {
        let (center, _) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.pause()
        center.play(answerID: answerB, utterances: ["B."])
        #expect(center.current == SpeechPlaybackCenter.PlaybackItem(answerID: answerB, state: .speaking))
    }

    @Test("La fin tardive de l'ancienne lecture n'efface pas la nouvelle")
    func lateFinishOfPreviousPlaybackIsIgnored() throws {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        let oldID = synthesizer.requests[0].playbackID
        center.play(answerID: answerB, utterances: ["B."])
        synthesizer.emit(.cancelled(oldID))
        synthesizer.emit(.finished(oldID))
        #expect(center.current == SpeechPlaybackCenter.PlaybackItem(answerID: answerB, state: .speaking))
    }

    // MARK: - Pause, reprise

    @Test("Pause puis reprise")
    func pauseThenResume() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        #expect(center.pause())
        #expect(center.state(for: answerA) == .paused)
        #expect(center.resume())
        #expect(center.state(for: answerA) == .speaking)
        #expect(synthesizer.pauseCalls == 1)
        #expect(synthesizer.resumeCalls == 1)
    }

    @Test("Le synthétiseur refuse la pause : l'état reste « en lecture »")
    func pauseRefused() {
        let (center, synthesizer) = makeCenter()
        synthesizer.pauseSucceeds = false
        center.play(answerID: answerA, utterances: ["A."])
        #expect(!center.pause())
        #expect(center.state(for: answerA) == .speaking)
    }

    @Test("Le synthétiseur refuse la reprise : l'état reste « en pause »")
    func resumeRefused() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.pause()
        synthesizer.resumeSucceeds = false
        #expect(!center.resume())
        #expect(center.state(for: answerA) == .paused)
    }

    @Test("Pause sans lecture, ou déjà en pause : rien ne se passe")
    func pauseWhenNotSpeaking() {
        let (center, synthesizer) = makeCenter()
        #expect(!center.pause())
        center.play(answerID: answerA, utterances: ["A."])
        center.pause()
        #expect(!center.pause())
        #expect(synthesizer.pauseCalls == 1)
    }

    @Test("Reprise sans pause : rien ne se passe")
    func resumeWhenNotPaused() {
        let (center, synthesizer) = makeCenter()
        #expect(!center.resume())
        center.play(answerID: answerA, utterances: ["A."])
        #expect(!center.resume())
        #expect(synthesizer.resumeCalls == 0)
    }

    @Test("togglePause : pause puis reprise, seulement pour la réponse lue")
    func togglePause() {
        let (center, _) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.togglePause(answerID: answerB)
        #expect(center.state(for: answerA) == .speaking)
        center.togglePause(answerID: answerA)
        #expect(center.state(for: answerA) == .paused)
        center.togglePause(answerID: answerA)
        #expect(center.state(for: answerA) == .speaking)
    }

    // MARK: - Arrêt

    @Test("Arrêter la lecture")
    func stopClearsCurrent() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.stop()
        #expect(center.current == nil)
        #expect(synthesizer.stopCalls == 1)
    }

    @Test("Arrêter sans lecture : le synthétiseur n'est pas appelé")
    func stopWhenIdleIsNoOp() {
        let (center, synthesizer) = makeCenter()
        center.stop()
        #expect(synthesizer.stopCalls == 0)
    }

    @Test("Arrêter une lecture en pause")
    func stopWhilePaused() {
        let (center, _) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.pause()
        center.stop()
        #expect(center.current == nil)
    }

    @Test("stop(answerID:) n'arrête que la lecture de cette réponse (message disparu)")
    func stopOnlyMatchingAnswer() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        center.stop(answerID: answerB)
        #expect(center.current?.answerID == answerA)
        #expect(synthesizer.stopCalls == 0)
        center.stop(answerID: answerA)
        #expect(center.current == nil)
        #expect(synthesizer.stopCalls == 1)
    }

    @Test("Après l'arrêt, la fin tardive de la lecture arrêtée est ignorée")
    func lateEventAfterStop() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        let id = synthesizer.requests[0].playbackID
        center.stop()
        synthesizer.emit(.cancelled(id))
        #expect(center.current == nil)
    }

    // MARK: - Fin naturelle et événements système

    @Test("La fin de la dernière phrase libère le centre")
    func finishClearsCurrent() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        synthesizer.emit(.finished(synthesizer.requests[0].playbackID))
        #expect(center.current == nil)
        #expect(center.state(for: answerA) == nil)
    }

    @Test("Une lecture annulée par le système (appel, interruption) libère le centre")
    func systemCancelClearsCurrent() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        synthesizer.emit(.cancelled(synthesizer.requests[0].playbackID))
        #expect(center.current == nil)
    }

    @Test("Un événement d'une lecture inconnue est ignoré")
    func unknownPlaybackEventIsIgnored() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        synthesizer.emit(.finished(UUID()))
        #expect(center.current?.answerID == answerA)
    }

    @Test("On peut relancer la même réponse après la fin de sa lecture")
    func replayAfterFinish() {
        let (center, synthesizer) = makeCenter()
        center.play(answerID: answerA, utterances: ["A."])
        synthesizer.emit(.finished(synthesizer.requests[0].playbackID))
        #expect(center.play(answerID: answerA, utterances: ["A."]))
        #expect(center.state(for: answerA) == .speaking)
        // La lecture terminée n'avait rien à arrêter.
        #expect(synthesizer.stopCalls == 0)
    }
}
