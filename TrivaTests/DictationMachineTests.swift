//
//  DictationMachineTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §2 : machine d'états pure de la dictée, chaque transition cas par cas.
//

import Testing
import Foundation
@testable import Triva

@Suite("Dictée : machine d'états")
struct DictationMachineTests {

    struct Case: Sendable, CustomTestStringConvertible {
        let from: DictationState
        let event: DictationEvent
        let expected: DictationState
        var testDescription: String { "\(from) + \(event) -> \(expected)" }
    }

    // MARK: - Transitions valides

    static let validTransitions: [Case] = [
        .init(from: .idle, event: .startRequested, expected: .requestingPermission),
        .init(from: .failed(.microphoneDenied), event: .startRequested, expected: .requestingPermission),
        .init(from: .requestingPermission, event: .permissionGranted, expected: .preparingModel(progress: nil)),
        .init(from: .requestingPermission, event: .failed(.microphoneDenied), expected: .failed(.microphoneDenied)),
        .init(from: .requestingPermission, event: .stopRequested, expected: .idle),
        .init(from: .preparingModel(progress: nil), event: .modelProgress(0.4), expected: .preparingModel(progress: 0.4)),
        .init(from: .preparingModel(progress: 0.4), event: .modelProgress(0.9), expected: .preparingModel(progress: 0.9)),
        .init(from: .preparingModel(progress: 0.4), event: .modelProgress(1.7), expected: .preparingModel(progress: 1)),
        .init(from: .preparingModel(progress: 0.4), event: .modelProgress(-3), expected: .preparingModel(progress: 0)),
        .init(from: .preparingModel(progress: 0.4), event: .modelReady, expected: .listening(partial: "")),
        .init(from: .preparingModel(progress: nil), event: .modelReady, expected: .listening(partial: "")),
        .init(from: .preparingModel(progress: nil), event: .failed(.modelDownloadFailed), expected: .failed(.modelDownloadFailed)),
        .init(from: .preparingModel(progress: 0.2), event: .stopRequested, expected: .idle),
        .init(from: .listening(partial: ""), event: .partialText("bon"), expected: .listening(partial: "bon")),
        .init(from: .listening(partial: "bon"), event: .partialText("bonjour"), expected: .listening(partial: "bonjour")),
        .init(from: .listening(partial: "bonjour"), event: .partialText(""), expected: .listening(partial: "")),
        .init(from: .listening(partial: "bonjour"), event: .stopRequested, expected: .finishing),
        .init(from: .listening(partial: ""), event: .endpointReached(.silenceAfterSpeech), expected: .finishing),
        .init(from: .listening(partial: ""), event: .endpointReached(.maxDuration), expected: .finishing),
        .init(from: .listening(partial: ""), event: .endpointReached(.noSpeech), expected: .failed(.noSpeechHeard)),
        .init(from: .listening(partial: "x"), event: .finished, expected: .idle),
        .init(from: .listening(partial: "x"), event: .failed(.microphoneBusy), expected: .failed(.microphoneBusy)),
        .init(from: .finishing, event: .finished, expected: .idle),
        .init(from: .finishing, event: .stopRequested, expected: .finishing),
        .init(from: .finishing, event: .failed(.unknown), expected: .failed(.unknown)),
        .init(from: .failed(.noSpeechHeard), event: .dismissed, expected: .idle),
    ]

    @Test("Transitions valides", arguments: validTransitions)
    func validTransition(_ testCase: Case) {
        #expect(DictationMachine.next(testCase.from, testCase.event) == testCase.expected)
    }

    // MARK: - Événements sans effet (l'état ne bouge pas)

    static let ignoredEvents: [Case] = [
        .init(from: .idle, event: .permissionGranted, expected: .idle),
        .init(from: .idle, event: .modelReady, expected: .idle),
        .init(from: .idle, event: .modelProgress(0.5), expected: .idle),
        .init(from: .idle, event: .partialText("x"), expected: .idle),
        .init(from: .idle, event: .stopRequested, expected: .idle),
        .init(from: .idle, event: .endpointReached(.noSpeech), expected: .idle),
        .init(from: .idle, event: .finished, expected: .idle),
        .init(from: .idle, event: .failed(.unknown), expected: .idle),
        .init(from: .idle, event: .dismissed, expected: .idle),
        .init(from: .requestingPermission, event: .startRequested, expected: .requestingPermission),
        .init(from: .requestingPermission, event: .modelReady, expected: .requestingPermission),
        .init(from: .requestingPermission, event: .partialText("x"), expected: .requestingPermission),
        .init(from: .requestingPermission, event: .finished, expected: .requestingPermission),
        .init(from: .requestingPermission, event: .dismissed, expected: .requestingPermission),
        .init(from: .preparingModel(progress: 0.3), event: .startRequested, expected: .preparingModel(progress: 0.3)),
        .init(from: .preparingModel(progress: 0.3), event: .permissionGranted, expected: .preparingModel(progress: 0.3)),
        .init(from: .preparingModel(progress: 0.3), event: .partialText("x"), expected: .preparingModel(progress: 0.3)),
        .init(from: .preparingModel(progress: 0.3), event: .endpointReached(.maxDuration), expected: .preparingModel(progress: 0.3)),
        .init(from: .preparingModel(progress: 0.3), event: .finished, expected: .preparingModel(progress: 0.3)),
        .init(from: .listening(partial: "a"), event: .startRequested, expected: .listening(partial: "a")),
        .init(from: .listening(partial: "a"), event: .permissionGranted, expected: .listening(partial: "a")),
        .init(from: .listening(partial: "a"), event: .modelReady, expected: .listening(partial: "a")),
        .init(from: .listening(partial: "a"), event: .modelProgress(0.5), expected: .listening(partial: "a")),
        .init(from: .listening(partial: "a"), event: .dismissed, expected: .listening(partial: "a")),
        .init(from: .finishing, event: .startRequested, expected: .finishing),
        .init(from: .finishing, event: .partialText("tard"), expected: .finishing),
        .init(from: .finishing, event: .endpointReached(.silenceAfterSpeech), expected: .finishing),
        .init(from: .finishing, event: .modelReady, expected: .finishing),
        .init(from: .finishing, event: .dismissed, expected: .finishing),
        .init(from: .failed(.noSpeechHeard), event: .partialText("x"), expected: .failed(.noSpeechHeard)),
        .init(from: .failed(.noSpeechHeard), event: .stopRequested, expected: .failed(.noSpeechHeard)),
        .init(from: .failed(.noSpeechHeard), event: .finished, expected: .failed(.noSpeechHeard)),
        .init(from: .failed(.noSpeechHeard), event: .failed(.unknown), expected: .failed(.noSpeechHeard)),
        .init(from: .failed(.noSpeechHeard), event: .modelReady, expected: .failed(.noSpeechHeard)),
    ]

    @Test("Événements hors contexte : l'état ne change pas", arguments: ignoredEvents)
    func ignoredEvent(_ testCase: Case) {
        #expect(DictationMachine.next(testCase.from, testCase.event) == testCase.expected)
    }

    // MARK: - Propriétés dérivées

    @Test("Un état actif est tout sauf idle et failed")
    func activeStates() {
        #expect(!DictationState.idle.isActive)
        #expect(!DictationState.failed(.unknown).isActive)
        #expect(DictationState.requestingPermission.isActive)
        #expect(DictationState.preparingModel(progress: nil).isActive)
        #expect(DictationState.listening(partial: "").isActive)
        #expect(DictationState.finishing.isActive)
    }

    @Test("Seul l'état d'écoute est « en écoute »")
    func listeningFlag() {
        #expect(DictationState.listening(partial: "").isListening)
        #expect(!DictationState.finishing.isListening)
        #expect(!DictationState.idle.isListening)
        #expect(!DictationState.preparingModel(progress: 0.5).isListening)
    }

    @Test("La panne n'est lisible que dans l'état d'échec")
    func failureAccessor() {
        #expect(DictationState.failed(.noSpeechHeard).failure == .noSpeechHeard)
        #expect(DictationState.idle.failure == nil)
        #expect(DictationState.listening(partial: "x").failure == nil)
    }

    // MARK: - Parcours complet

    @Test("Parcours normal : demande, modèle, écoute, arrêt, fin")
    func happyPath() {
        let events: [DictationEvent] = [
            .startRequested, .permissionGranted, .modelProgress(0.5), .modelReady,
            .partialText("bon"), .partialText("bonjour"), .stopRequested, .finished,
        ]
        let states = events.reduce(into: [DictationState.idle]) { states, event in
            states.append(DictationMachine.next(states[states.count - 1], event))
        }
        #expect(states == [
            .idle, .requestingPermission, .preparingModel(progress: nil), .preparingModel(progress: 0.5),
            .listening(partial: ""), .listening(partial: "bon"), .listening(partial: "bonjour"), .finishing, .idle,
        ])
    }
}
