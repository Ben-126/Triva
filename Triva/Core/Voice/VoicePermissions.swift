//
//  VoicePermissions.swift
//  Triva
//
//  Spec 2.7 (voix), §0 et §4.2 : on ne demande que le MICRO (comme l'exemple Apple d'OS 27), au premier
//  toucher du bouton, jamais au lancement. La reconnaissance vocale n'est demandée que si
//  `requiresSpeechAuthorization` passe à `true` (une ligne), si l'essai sur appareil l'exige.
//

import Foundation
import AVFoundation
import Speech

/// État d'une autorisation, indépendant de l'API système.
nonisolated enum MicrophoneAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case restricted
    case authorized

    init(_ status: AVAuthorizationStatus) {
        switch status {
        case .authorized: self = .authorized
        case .denied: self = .denied
        case .restricted: self = .restricted
        default: self = .notDetermined
        }
    }
}

/// Micro. Le vrai appelle `AVCaptureDevice` ; les tests injectent un faux (aucun test ne déclenche l'invite).
nonisolated protocol MicrophonePermissionProviding: Sendable {
    var status: MicrophoneAuthorization { get }
    /// Affiche l'invite système si l'état est « pas encore décidé ». Vrai si accordé.
    func request() async -> Bool
}

/// Reconnaissance vocale (autorisation « Reconnaissance vocale » de Réglages). Dormante par défaut.
nonisolated protocol SpeechAuthorizationProviding: Sendable {
    var status: MicrophoneAuthorization { get }
    func request() async -> Bool
}

nonisolated struct SystemMicrophonePermission: MicrophonePermissionProviding {
    init() {}

    var status: MicrophoneAuthorization {
        MicrophoneAuthorization(AVCaptureDevice.authorizationStatus(for: .audio))
    }

    func request() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }
}

/// Seul usage de `SFSpeechRecognizer` dans Triva : sa méthode STATIQUE d'autorisation, qui ne lance
/// aucune reconnaissance (la reconnaissance, elle, passe par `SpeechAnalyzer`, sur l'appareil).
nonisolated struct SystemSpeechAuthorization: SpeechAuthorizationProviding {
    init() {}

    var status: MicrophoneAuthorization {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .authorized
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .notDetermined
        }
    }

    func request() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }
}

nonisolated enum VoicePermissions {

    /// Choix de la spec (réversible) : la reconnaissance vocale n'est pas demandée. Si l'essai sur
    /// appareil montre une erreur d'autorisation, passer cette constante à `true`.
    static let requiresSpeechAuthorization = false

    /// S'assure que la dictée peut démarrer. Ne retourne rien si tout est accordé ;
    /// sinon lance la `DictationFailure` correspondante. Le micro est vérifié avant la reconnaissance vocale.
    static func ensureAccess(
        microphone: some MicrophonePermissionProviding,
        speech: (any SpeechAuthorizationProviding)? = nil,
        requiresSpeech: Bool = requiresSpeechAuthorization
    ) async throws {
        try await ensureMicrophone(microphone)
        if requiresSpeech, let speech {
            try await ensureSpeech(speech)
        }
    }

    private static func ensureMicrophone(_ microphone: some MicrophonePermissionProviding) async throws {
        switch microphone.status {
        case .authorized:
            return
        case .restricted:
            throw DictationFailure.microphoneRestricted
        case .denied:
            throw DictationFailure.microphoneDenied
        case .notDetermined:
            guard await microphone.request() else { throw DictationFailure.microphoneDenied }
        }
    }

    private static func ensureSpeech(_ speech: some SpeechAuthorizationProviding) async throws {
        switch speech.status {
        case .authorized:
            return
        case .denied, .restricted:
            throw DictationFailure.speechRecognitionDenied
        case .notDetermined:
            guard await speech.request() else { throw DictationFailure.speechRecognitionDenied }
        }
    }
}
