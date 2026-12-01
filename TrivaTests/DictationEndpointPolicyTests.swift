//
//  DictationEndpointPolicyTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §2 : fin automatique de la dictée, horloge fournie par le test.
//

import Testing
import Foundation
@testable import Triva

@Suite("Dictée : fin automatique")
struct DictationEndpointPolicyTests {

    private static let t0 = ContinuousClock.now

    private func at(_ offset: Duration) -> ContinuousClock.Instant { Self.t0.advanced(by: offset) }

    private func policy() -> DictationEndpointPolicy { DictationEndpointPolicy(startedAt: Self.t0) }

    @Test("Les seuils sont ceux de la spec")
    func thresholds() {
        #expect(DictationEndpointPolicy.silenceAfterSpeech == .milliseconds(2_500))
        #expect(DictationEndpointPolicy.noSpeech == .seconds(8))
        #expect(DictationEndpointPolicy.maxDuration == .seconds(60))
    }

    @Test("Au départ, on continue d'écouter")
    func startsListening() {
        #expect(policy().decision(at: at(.zero)) == .keepListening)
    }

    // MARK: - 8 s sans aucune parole

    struct Boundary: Sendable, CustomTestStringConvertible {
        let elapsed: Duration
        let expected: DictationEndpointDecision
        var testDescription: String { "\(elapsed) -> \(expected)" }
    }

    @Test("Sans parole : on continue juste avant 8 s, on s'arrête à 8 s", arguments: [
        Boundary(elapsed: .milliseconds(7_999), expected: .keepListening),
        Boundary(elapsed: .seconds(8), expected: .stop(.noSpeech)),
        Boundary(elapsed: .milliseconds(8_001), expected: .stop(.noSpeech)),
        Boundary(elapsed: .seconds(30), expected: .stop(.noSpeech)),
    ])
    func noSpeechBoundary(_ boundary: Boundary) {
        #expect(policy().decision(at: at(boundary.elapsed)) == boundary.expected)
    }

    @Test("Un résultat vide ou blanc ne compte pas comme de la parole")
    func emptyResultIsNotSpeech() {
        let p = policy().recordingResult(text: "   ", at: at(.seconds(1))).recordingResult(text: "", at: at(.seconds(2)))
        #expect(p.decision(at: at(.seconds(8))) == .stop(.noSpeech))
    }

    // MARK: - 2,5 s de silence après la parole

    @Test("Après un résultat : on continue juste avant 2,5 s, on s'arrête à 2,5 s", arguments: [
        Boundary(elapsed: .milliseconds(1_000), expected: .keepListening),
        Boundary(elapsed: .milliseconds(3_499), expected: .keepListening),
        Boundary(elapsed: .milliseconds(3_500), expected: .stop(.silenceAfterSpeech)),
        Boundary(elapsed: .milliseconds(3_501), expected: .stop(.silenceAfterSpeech)),
        Boundary(elapsed: .seconds(9), expected: .stop(.silenceAfterSpeech)),
    ])
    func silenceBoundary(_ boundary: Boundary) {
        // Résultat à 1 s : le seuil tombe à 3,5 s.
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(1)))
        #expect(p.decision(at: at(boundary.elapsed)) == boundary.expected)
    }

    @Test("Après la parole, le seuil de 8 s sans parole ne s'applique plus")
    func noSpeechRuleDoesNotApplyAfterSpeech() {
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(7)))
        #expect(p.decision(at: at(.milliseconds(8_500))) == .keepListening)
    }

    @Test("Chaque nouveau résultat repousse la fin de 2,5 s")
    func newResultPostpones() {
        let p = policy()
            .recordingResult(text: "bon", at: at(.seconds(1)))
            .recordingResult(text: "bonjour", at: at(.milliseconds(3_000)))
        #expect(p.decision(at: at(.milliseconds(5_499))) == .keepListening)
        #expect(p.decision(at: at(.milliseconds(5_500))) == .stop(.silenceAfterSpeech))
    }

    @Test("Un résultat vide après de la parole ne repousse pas la fin")
    func emptyResultDoesNotPostpone() {
        let p = policy()
            .recordingResult(text: "bonjour", at: at(.seconds(1)))
            .recordingResult(text: "", at: at(.seconds(3)))
        #expect(p.decision(at: at(.milliseconds(3_500))) == .stop(.silenceAfterSpeech))
    }

    // MARK: - 60 s au total

    @Test("On parle sans s'arrêter : fin à 60 s pile, pas avant", arguments: [
        Boundary(elapsed: .milliseconds(59_999), expected: .keepListening),
        Boundary(elapsed: .seconds(60), expected: .stop(.maxDuration)),
        Boundary(elapsed: .milliseconds(60_001), expected: .stop(.maxDuration)),
    ])
    func maxDurationBoundary(_ boundary: Boundary) {
        // Un résultat toutes les secondes jusqu'à 59 s : le silence ne se déclenche jamais.
        let p = (1...59).reduce(policy()) { $0.recordingResult(text: "mot", at: at(.seconds($1))) }
        let probe = boundary.elapsed
        // Dernier résultat à 59 s : à 59,999 s, 0,999 s de silence seulement ; à 60 s, 1 s ; la limite totale l'emporte.
        #expect(p.decision(at: at(probe)) == boundary.expected)
    }

    @Test("La limite totale passe avant le silence quand les deux sont atteints")
    func maxDurationWins() {
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(1)))
        #expect(p.decision(at: at(.seconds(61))) == .stop(.maxDuration))
    }

    // MARK: - Prochaine échéance (pour dormir juste ce qu'il faut)

    @Test("Sans parole, la prochaine échéance est celle des 8 s")
    func nextDecisionNoSpeech() {
        #expect(policy().timeUntilNextDecision(at: at(.seconds(3))) == .seconds(5))
        #expect(policy().timeUntilNextDecision(at: at(.seconds(8))) == .zero)
        #expect(policy().timeUntilNextDecision(at: at(.seconds(20))) == .zero)
    }

    @Test("Après un résultat, la prochaine échéance est celle des 2,5 s")
    func nextDecisionAfterSpeech() {
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(1)))
        #expect(p.timeUntilNextDecision(at: at(.seconds(2))) == .milliseconds(1_500))
        #expect(p.timeUntilNextDecision(at: at(.milliseconds(3_500))) == .zero)
    }

    @Test("Proche des 60 s, l'échéance totale passe avant celle du silence")
    func nextDecisionNearMax() {
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(59)))
        #expect(p.timeUntilNextDecision(at: at(.milliseconds(59_500))) == .milliseconds(500))
    }

    @Test("À l'échéance annoncée, la décision est bien « arrêter »")
    func nextDecisionIsConsistent() {
        let p = policy().recordingResult(text: "bonjour", at: at(.seconds(2)))
        let now = at(.seconds(3))
        let wait = p.timeUntilNextDecision(at: now)
        #expect(p.decision(at: now) == .keepListening)
        #expect(p.decision(at: now.advanced(by: wait)) != .keepListening)
    }
}
