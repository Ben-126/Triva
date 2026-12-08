//
//  SearchFailureProgressTests.swift
//  TrivaTests
//
//  W30 : l'activité en direct affichait « La recherche n'a pas abouti » après un échec survenu iPhone verrouillé, alors
//  que la réponse rédigée et ses sources étaient gardées. Un échec dû à la suspension finit « interrompue ».
//

import Foundation
import Testing
@testable import Triva

@Suite("Activité en direct : étape finale d'un échec")
struct SearchFailureProgressTests {
    /// Échecs que la suspension par le système explique (Apple Intelligence limité, réseau coupé, trousseau fermé…).
    nonisolated private static let suspensionFailures: [any Error & Sendable] = [
        AppleIntelligenceGenerationError.rateLimited,
        AppleIntelligenceGenerationError.timeout,
        AppleIntelligenceError.generationFailed(description: "arrière-plan"),
        URLError(.networkConnectionLost),
        URLError(.notConnectedToInternet),
        URLError(.timedOut),
        LockedDeviceError.deviceLocked,
        ChatViewModelError.emptyResponse,
        MLXProviderError.unavailableInBackground,
    ]

    @Test("App en arrière-plan : un échec lié à la suspension finit « interrompue », jamais « échec »",
          arguments: suspensionFailures.indices)
    func backgroundFailureIsInterrupted(index: Int) {
        let error = Self.suspensionFailures[index]
        #expect(SearchFailureProgress.terminalEvent(for: error, isAppActive: false, isDeviceLocked: false) == .interrupted)
    }

    @Test("Appareil verrouillé (même app encore active) : « interrompue »", arguments: suspensionFailures.indices)
    func lockedFailureIsInterrupted(index: Int) {
        let error = Self.suspensionFailures[index]
        #expect(SearchFailureProgress.terminalEvent(for: error, isAppActive: true, isDeviceLocked: true) == .interrupted)
    }

    @Test("App active, appareil déverrouillé : un vrai échec reste « échec » (pas de faux « interrompue »)",
          arguments: suspensionFailures.indices)
    func foregroundFailureStaysFailed(index: Int) {
        let error = Self.suspensionFailures[index]
        #expect(SearchFailureProgress.terminalEvent(for: error, isAppActive: true, isDeviceLocked: false) == .failed)
    }

    @Test("Une annulation n'est jamais un échec, où que soit l'app",
          arguments: [true, false])
    func cancellationIsInterrupted(isAppActive: Bool) {
        #expect(SearchFailureProgress.terminalEvent(for: CancellationError(), isAppActive: isAppActive, isDeviceLocked: false) == .interrupted)
        #expect(SearchFailureProgress.terminalEvent(for: URLError(.cancelled), isAppActive: isAppActive, isDeviceLocked: false) == .interrupted)
    }

    @Test("Échecs sans rapport avec la suspension : « échec » même en arrière-plan", arguments: [
        AppleIntelligenceGenerationError.contextWindowExceeded,
        .guardrailViolation,
        .refusal,
        .unsupportedLanguage,
    ])
    func unrelatedFailureStaysFailed(cause: AppleIntelligenceGenerationError) {
        #expect(SearchFailureProgress.terminalEvent(for: cause, isAppActive: false, isDeviceLocked: true) == .failed)
    }

    @Test("Accord pour l'IA cloud manquant : « échec » même en arrière-plan")
    func consentFailureStaysFailed() {
        let consentError = CloudAIConsentError.notGranted(providerID: "openai")
        #expect(SearchFailureProgress.terminalEvent(for: consentError, isAppActive: false, isDeviceLocked: false) == .failed)
    }

    @Test("Bout à bout : « interrompue » mène l'activité à l'étape interrompue, pas à l'étape d'échec")
    func eventDrivesTheActivityToInterrupted() {
        var state = SearchActivityStage.next(.initial, event: .started(question: "q", conversationID: nil))
        state = SearchActivityStage.next(state, event: .sources(count: 6))
        state = SearchActivityStage.next(state, event: .writing)
        let event = SearchFailureProgress.terminalEvent(
            for: AppleIntelligenceGenerationError.rateLimited, isAppActive: false, isDeviceLocked: true)
        state = SearchActivityStage.next(state, event: event)
        #expect(state.stage == .interrupted)
        #expect(state.stage != .failed)
    }
}
