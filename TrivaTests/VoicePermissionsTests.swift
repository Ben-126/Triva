//
//  VoicePermissionsTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §0 et §4.2 : on ne demande que le micro, au premier toucher. Aucun test n'appelle
//  le vrai `requestAccess` (invite TCC = approbation humaine).
//

import Testing
import Foundation
import AVFoundation
import Synchronization
@testable import Triva

@Suite("Dictée : autorisations")
struct VoicePermissionsTests {

    private nonisolated final class FakeMicrophone: MicrophonePermissionProviding {
        let status: MicrophoneAuthorization
        private let answer: Bool
        private let calls = Mutex(0)
        var requestCount: Int { calls.withLock { $0 } }

        init(status: MicrophoneAuthorization, answer: Bool = true) {
            self.status = status
            self.answer = answer
        }

        func request() async -> Bool {
            calls.withLock { $0 += 1 }
            return answer
        }
    }

    private nonisolated final class FakeSpeech: SpeechAuthorizationProviding {
        let status: MicrophoneAuthorization
        private let answer: Bool
        private let calls = Mutex(0)
        var requestCount: Int { calls.withLock { $0 } }

        init(status: MicrophoneAuthorization, answer: Bool = true) {
            self.status = status
            self.answer = answer
        }

        func request() async -> Bool {
            calls.withLock { $0 += 1 }
            return answer
        }
    }

    @Test("Le choix de la spec : la reconnaissance vocale n'est pas demandée")
    func speechAuthorizationIsOffByDefault() {
        #expect(VoicePermissions.requiresSpeechAuthorization == false)
    }

    @Test("Les 4 états du système sont reconnus", arguments: [
        (AVAuthorizationStatus.notDetermined, MicrophoneAuthorization.notDetermined),
        (.denied, .denied),
        (.restricted, .restricted),
        (.authorized, .authorized),
    ])
    func statusMapping(_ pair: (AVAuthorizationStatus, MicrophoneAuthorization)) {
        #expect(MicrophoneAuthorization(pair.0) == pair.1)
    }

    @Test("Micro déjà autorisé : aucune demande")
    func alreadyAuthorized() async throws {
        let mic = FakeMicrophone(status: .authorized)
        try await VoicePermissions.ensureAccess(microphone: mic)
        #expect(mic.requestCount == 0)
    }

    @Test("Premier toucher : on demande une fois, et on continue si c'est accepté")
    func firstTapRequestsOnce() async throws {
        let mic = FakeMicrophone(status: .notDetermined, answer: true)
        try await VoicePermissions.ensureAccess(microphone: mic)
        #expect(mic.requestCount == 1)
    }

    @Test("Premier toucher refusé : « micro refusé »")
    func firstTapRefused() async {
        let mic = FakeMicrophone(status: .notDetermined, answer: false)
        await #expect(throws: DictationFailure.microphoneDenied) {
            try await VoicePermissions.ensureAccess(microphone: mic)
        }
        #expect(mic.requestCount == 1)
    }

    @Test("Micro déjà refusé : erreur sans nouvelle demande (le système ne la redemande pas)")
    func previouslyDenied() async {
        let mic = FakeMicrophone(status: .denied)
        await #expect(throws: DictationFailure.microphoneDenied) {
            try await VoicePermissions.ensureAccess(microphone: mic)
        }
        #expect(mic.requestCount == 0)
    }

    @Test("Micro bloqué (contrôle parental) : « micro bloqué », sans demande")
    func restricted() async {
        let mic = FakeMicrophone(status: .restricted)
        await #expect(throws: DictationFailure.microphoneRestricted) {
            try await VoicePermissions.ensureAccess(microphone: mic)
        }
        #expect(mic.requestCount == 0)
    }

    @Test("Réglage par défaut : la reconnaissance vocale n'est jamais interrogée")
    func speechNotConsultedByDefault() async throws {
        let mic = FakeMicrophone(status: .authorized)
        let speech = FakeSpeech(status: .denied)
        try await VoicePermissions.ensureAccess(microphone: mic, speech: speech)
        #expect(speech.requestCount == 0)
    }

    @Test("Si on l'active (une ligne) : la reconnaissance vocale est demandée après le micro")
    func speechRequestedWhenRequired() async throws {
        let mic = FakeMicrophone(status: .authorized)
        let speech = FakeSpeech(status: .notDetermined, answer: true)
        try await VoicePermissions.ensureAccess(microphone: mic, speech: speech, requiresSpeech: true)
        #expect(speech.requestCount == 1)
    }

    @Test("Reconnaissance vocale refusée : erreur dédiée")
    func speechDenied() async {
        let mic = FakeMicrophone(status: .authorized)
        let speech = FakeSpeech(status: .denied)
        await #expect(throws: DictationFailure.speechRecognitionDenied) {
            try await VoicePermissions.ensureAccess(microphone: mic, speech: speech, requiresSpeech: true)
        }
    }

    @Test("Micro refusé : la reconnaissance vocale n'est même pas demandée")
    func micDeniedStopsBeforeSpeech() async {
        let mic = FakeMicrophone(status: .denied)
        let speech = FakeSpeech(status: .notDetermined)
        await #expect(throws: DictationFailure.microphoneDenied) {
            try await VoicePermissions.ensureAccess(microphone: mic, speech: speech, requiresSpeech: true)
        }
        #expect(speech.requestCount == 0)
    }
}
