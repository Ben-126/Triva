//
//  DictationMachine.swift
//  Triva
//
//  Spec 2.7 (voix), §2 : transitions de la dictée. Fonction pure : un événement hors contexte
//  laisse l'état tel quel (jamais de plantage sur un rappel tardif du système).
//

import Foundation

nonisolated enum DictationMachine {

    static func next(_ state: DictationState, _ event: DictationEvent) -> DictationState {
        switch event {
        case .startRequested:
            return start(from: state)
        case .permissionGranted:
            return state == .requestingPermission ? .preparingModel(progress: nil) : state
        case .modelProgress(let value):
            return progress(value, in: state)
        case .modelReady:
            if case .preparingModel = state { return .listening(partial: "") }
            return state
        case .partialText(let text):
            return state.isListening ? .listening(partial: text) : state
        case .stopRequested:
            return stop(from: state)
        case .endpointReached(let reason):
            return endpoint(reason, from: state)
        case .finished:
            return finish(from: state)
        case .failed(let failure):
            return state.isActive ? .failed(failure) : state
        case .dismissed:
            return state.failure == nil ? state : .idle
        }
    }

    private static func start(from state: DictationState) -> DictationState {
        switch state {
        case .idle, .failed: .requestingPermission
        default: state
        }
    }

    private static func progress(_ value: Double, in state: DictationState) -> DictationState {
        guard case .preparingModel = state else { return state }
        return .preparingModel(progress: min(max(value, 0), 1))
    }

    private static func stop(from state: DictationState) -> DictationState {
        switch state {
        case .requestingPermission, .preparingModel: .idle
        case .listening, .finishing: .finishing
        case .idle, .failed: state
        }
    }

    private static func endpoint(_ reason: DictationEndpointReason, from state: DictationState) -> DictationState {
        guard state.isListening else { return state }
        return reason == .noSpeech ? .failed(.noSpeechHeard) : .finishing
    }

    private static func finish(from state: DictationState) -> DictationState {
        switch state {
        case .listening, .finishing: .idle
        default: state
        }
    }
}
