//
//  DictationFailure.swift
//  Triva
//
//  Spec 2.7 (voix), §4.2 : les erreurs de la dictée et leurs textes (tous « à valider par Ben »).
//  Données pures : aucune dépendance à l'interface.
//

import Foundation
import AVFoundation
import Speech

/// Raison pour laquelle la dictée n'a pas pu démarrer ou s'est arrêtée en échec.
nonisolated enum DictationFailure: Error, Equatable, Sendable, CaseIterable {
    case microphoneDenied
    case microphoneRestricted
    case microphoneUnavailable
    case microphoneBusy
    case modelDownloadFailed
    case localeUnsupported
    case noSpeechHeard
    case anotherDictationRunning
    /// Dormant : n'arrive que si `VoicePermissions.requiresSpeechAuthorization` passe à `true`.
    case speechRecognitionDenied
    case unknown

    /// Texte affiché dans la ligne de la barre de saisie (jamais dans une alerte).
    var message: String {
        switch self {
        case .microphoneDenied:
            "Triva n'a pas accès au micro. Tu peux l'autoriser dans Réglages."
        case .microphoneRestricted:
            "Le micro est bloqué sur cet appareil."
        case .microphoneUnavailable:
            "Aucun micro n'est disponible sur cet appareil."
        case .microphoneBusy:
            "Le micro est utilisé par une autre app."
        case .modelDownloadFailed:
            "Pour dicter la première fois, ton appareil doit télécharger la reconnaissance vocale d'Apple. Connecte-toi à Internet puis réessaie."
        case .localeUnsupported:
            "La dictée n'est pas disponible dans la langue de ton appareil."
        case .noSpeechHeard:
            "Je n'ai rien entendu."
        case .anotherDictationRunning:
            "Une dictée est déjà en cours dans une autre fenêtre."
        case .speechRecognitionDenied:
            "Triva n'a pas accès à la reconnaissance vocale. Tu peux l'autoriser dans Réglages."
        case .unknown:
            "La dictée n'a pas pu démarrer. Réessaie."
        }
    }

    /// Vrai quand l'utilisateur peut corriger lui-même dans Réglages. Ouvrir l'URL est le travail de l'interface.
    var offersSettingsLink: Bool {
        self == .microphoneDenied || self == .speechRecognitionDenied
    }
}

// MARK: - Correspondance avec les erreurs du système

nonisolated extension DictationFailure {

    /// Convertit une erreur quelconque (système, ou déjà une `DictationFailure`).
    static func from(_ error: any Error) -> DictationFailure {
        if let failure = error as? DictationFailure { return failure }
        let nsError = error as NSError
        switch nsError.domain {
        case SFSpeechErrorDomain:
            return fromSpeechCode(nsError.code)
        case AVFoundationErrorDomain:
            return fromCaptureCode(nsError.code)
        default:
            return .unknown
        }
    }

    /// Erreur survenue pendant le téléchargement du modèle : tout ce qui n'est pas déjà typé
    /// se lit comme « télécharger la reconnaissance vocale, connecte-toi à Internet ».
    static func fromDownload(_ error: any Error) -> DictationFailure {
        (error as? DictationFailure) ?? .modelDownloadFailed
    }

    private static func fromSpeechCode(_ code: Int) -> DictationFailure {
        switch code {
        case SFSpeechError.Code.insufficientResources.rawValue:
            .anotherDictationRunning
        case SFSpeechError.Code.cannotConfigureAudioSystem.rawValue:
            .microphoneBusy
        case SFSpeechError.Code.noModel.rawValue,
             SFSpeechError.Code.assetLocaleNotAllocated.rawValue:
            .modelDownloadFailed
        case SFSpeechError.Code.cannotAllocateUnsupportedLocale.rawValue:
            .localeUnsupported
        default:
            .unknown
        }
    }

    private static func fromCaptureCode(_ code: Int) -> DictationFailure {
        switch code {
        case AVError.Code.deviceInUseByAnotherApplication.rawValue:
            .microphoneBusy
        case AVError.Code.applicationIsNotAuthorizedToUseDevice.rawValue:
            .microphoneDenied
        default:
            .unknown
        }
    }
}
