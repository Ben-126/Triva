//
//  DictatedAnswerReadingTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : branchement de la lecture automatique. La décision est pure : attendre la fin de la
//  réponse dictée, la lire, ou l'oublier.
//

import Foundation
import Testing
@testable import Triva

@Suite("Lecture automatique : décision")
struct DictatedAnswerReadingTests {
    private let pending = UUID()

    private func decide(
        pending: UUID?, answer: UUID, assistant: Bool = true, status: ChatViewModel.Message.Status = .completed,
        setting: Bool = true, voiceOver: Bool = false, active: Bool = true
    ) -> DictatedAnswerReading.Decision {
        DictatedAnswerReading.decide(
            pendingAnswerID: pending, answerID: answer, isAssistant: assistant, status: status,
            setting: setting, isVoiceOverRunning: voiceOver, isSceneActive: active
        )
    }

    @Test("Réponse terminée, tout est réuni : on lit")
    func reads() {
        #expect(decide(pending: pending, answer: pending) == .read)
    }

    @Test("Pas de question dictée en attente, ou une autre réponse : on ignore")
    func ignoresOthers() {
        #expect(decide(pending: nil, answer: pending) == .ignore)
        #expect(decide(pending: UUID(), answer: pending) == .ignore)
        #expect(decide(pending: pending, answer: pending, assistant: false) == .ignore)
    }

    @Test("Réponse en cours de flux : on attend")
    func waitsWhileStreaming() {
        #expect(decide(pending: pending, answer: pending, status: .streaming) == .wait)
    }

    @Test("Échec, interruption, aucune source fiable : on oublie, jamais lu plus tard",
          arguments: [ChatViewModel.Message.Status.failed, .interrupted, .noReliableSources])
    func discardsNonCompleted(status: ChatViewModel.Message.Status) {
        #expect(decide(pending: pending, answer: pending, status: status) == .discard)
    }

    @Test("Réglage éteint, VoiceOver actif ou app pas au premier plan : on oublie")
    func discardsWhenPolicySaysNo() {
        #expect(decide(pending: pending, answer: pending, setting: false) == .discard)
        #expect(decide(pending: pending, answer: pending, voiceOver: true) == .discard)
        #expect(decide(pending: pending, answer: pending, active: false) == .discard)
    }
}
