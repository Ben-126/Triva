//
//  SpeechPresenceTrackerTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission D) : « le message disparaît » -> la lecture s'arrête, mais PAS quand la vue est seulement
//  remplacée (iPhone Duo plié/déplié) ni quand une autre fenêtre montre encore la même réponse (iPad, Mac).
//  Le délai de grâce est injecté : le test déclenche lui-même la fin du délai.
//

import Foundation
import Testing
@testable import Triva

@Suite("Présence des boutons de lecture")
@MainActor
struct SpeechPresenceTrackerTests {
    private let answer = UUID()
    private let other = UUID()

    @MainActor
    private final class Harness {
        var stopped: [UUID] = []
        var pending: [(id: UUID, fire: @MainActor () -> Void)] = []
        let tracker: SpeechPresenceTracker

        init() {
            // Réservation séparée : le tracker capture des fermetures qui écrivent dans ce banc d'essai.
            var stoppedBox: ((UUID) -> Void)?
            var scheduleBox: ((UUID, @escaping @MainActor () -> Void) -> Void)?
            tracker = SpeechPresenceTracker(
                stop: { stoppedBox?($0) },
                scheduleGraceEnd: { id, fire in scheduleBox?(id, fire) }
            )
            stoppedBox = { [unowned self] in stopped.append($0) }
            scheduleBox = { [unowned self] id, fire in pending.append((id, fire)) }
        }

        func endGrace(at index: Int) { pending[index].fire() }
    }

    @Test("Un seul bouton qui disparaît puis rien : la lecture s'arrête à la fin du délai")
    func lastViewGoneStops() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)
        #expect(h.stopped.isEmpty, "pas d'arrêt avant la fin du délai")
        h.endGrace(at: 0)
        #expect(h.stopped == [answer])
    }

    @Test("Duo plier/déplier : l'ancienne vue disparaît, la nouvelle apparaît dans le délai : pas d'arrêt")
    func foldKeepsReading() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)
        h.tracker.appeared(answer)
        h.endGrace(at: 0)
        #expect(h.stopped.isEmpty)
    }

    @Test("Nouvelle vue apparue AVANT la disparition de l'ancienne (ordre inverse) : pas d'arrêt")
    func appearBeforeDisappear() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)
        h.pending.forEach { $0.fire() }
        #expect(h.stopped.isEmpty)
    }

    @Test("Deux fenêtres montrent la réponse, l'une se ferme : la lecture continue")
    func secondWindowKeepsReading() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)
        h.pending.forEach { $0.fire() }
        #expect(h.stopped.isEmpty)
        h.tracker.disappeared(answer)
        if let last = h.pending.last { last.fire() }
        #expect(h.stopped == [answer])
    }

    @Test("Conversation changée ou relance en mode Rapide (bouton disparu, rien ne revient) : arrêt")
    func conversationChangeStops() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.appeared(other)
        h.tracker.disappeared(answer)
        h.tracker.disappeared(other)
        h.pending.forEach { $0.fire() }
        #expect(Set(h.stopped) == [answer, other])
    }

    @Test("Un délai ancien ne coupe pas une disparition plus récente avant sa propre fin de délai")
    func staleGraceDoesNotCutEarly() {
        let h = Harness()
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)      // délai 0
        h.tracker.appeared(answer)
        h.tracker.disappeared(answer)      // délai 1
        h.endGrace(at: 0)
        #expect(h.stopped.isEmpty, "le délai 0 est périmé : la dernière disparition n'a pas fini sa grâce")
        h.endGrace(at: 1)
        #expect(h.stopped == [answer])
    }

    @Test("Disparition sans apparition connue : jamais de compteur négatif, un retour suivant compte pour un")
    func neverNegative() {
        let h = Harness()
        h.tracker.disappeared(answer)
        h.tracker.appeared(answer)
        h.pending.forEach { $0.fire() }
        #expect(h.stopped.isEmpty)
    }

    @Test("Le délai de grâce réel est de 400 ms")
    func graceValue() {
        #expect(SpeechPresenceTracker.grace == .milliseconds(400))
    }

    @Test("L'arrêt réel passe par le centre : seule la réponse concernée est arrêtée")
    func stopsOnlyThatAnswerOnTheCenter() {
        let synth = FakeSpeechSynthesizer()
        let center = SpeechPlaybackCenter(synthesizer: synth, languageResolver: { _ in "fr-FR" })
        center.play(answerID: answer, utterances: ["Bonjour."])
        var fires: [@MainActor () -> Void] = []
        let tracker = SpeechPresenceTracker(
            stop: { center.stop(answerID: $0) },
            scheduleGraceEnd: { _, fire in fires.append(fire) }
        )
        tracker.appeared(other)
        tracker.disappeared(other)
        fires.forEach { $0() }
        #expect(center.state(for: answer) == .speaking, "une autre réponse qui disparaît ne coupe pas celle-ci")
        tracker.appeared(answer)
        tracker.disappeared(answer)
        if let last = fires.last { last() }
        #expect(center.current == nil)
    }
}
