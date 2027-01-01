//
//  DictationFailure.swift
//  Triva
//
//  Spec 2.7 (voix), §4.2 : les erreurs de la dictée et leurs textes (tous validés par Ben le 2027-01-01).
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
            String(localized: "Triva n'a pas accès au micro. Tu peux l'autoriser dans Réglages.", comment: "Message sous la barre de saisie quand la dictée est impossible : l'utilisateur a refusé l'accès au micro. « Réglages » est le nom de l'app Réglages du système (Settings sur iPhone et iPad, System Settings sur Mac), pas les réglages de Triva.")
        case .microphoneRestricted:
            String(localized: "Le micro est bloqué sur cet appareil.", comment: "Message sous la barre de saisie quand la dictée est impossible : le micro est interdit par une restriction de l'appareil (contrôle parental, profil de gestion).")
        case .microphoneUnavailable:
            String(localized: "Aucun micro n'est disponible sur cet appareil.", comment: "Message sous la barre de saisie quand la dictée est impossible : l'appareil n'a aucun micro utilisable.")
        case .microphoneBusy:
            String(localized: "Le micro est utilisé par une autre app.", comment: "Message sous la barre de saisie quand la dictée est impossible : une autre application utilise déjà le micro (appel, enregistrement).")
        case .modelDownloadFailed:
            String(localized: "Pour dicter la première fois, ton appareil doit télécharger la reconnaissance vocale d'Apple. Connecte-toi à Internet puis réessaie.", comment: "Message sous la barre de saisie quand la dictée est impossible : le modèle de reconnaissance vocale d'Apple n'est pas encore sur l'appareil et le téléchargement a échoué. Deux phrases, tutoiement.")
        case .localeUnsupported:
            String(localized: "La dictée n'est pas disponible dans la langue de ton appareil.", comment: "Message sous la barre de saisie quand la dictée est impossible : la reconnaissance vocale d'Apple ne gère pas la langue de l'appareil. « Dictée » = saisie du texte à la voix.")
        case .noSpeechHeard:
            String(localized: "Je n'ai rien entendu.", comment: "Message sous la barre de saisie quand la dictée s'est arrêtée sans avoir entendu de parole. C'est l'app qui parle (« je »).")
        case .anotherDictationRunning:
            String(localized: "Une dictée est déjà en cours dans une autre fenêtre.", comment: "Message sous la barre de saisie quand la dictée est impossible : une autre fenêtre de Triva (Mac, iPad) est déjà en train d'écouter. Une seule dictée à la fois.")
        case .speechRecognitionDenied:
            String(localized: "Triva n'a pas accès à la reconnaissance vocale. Tu peux l'autoriser dans Réglages.", comment: "Message sous la barre de saisie quand la dictée est impossible : l'utilisateur a refusé la reconnaissance vocale. « Réglages » est le nom de l'app Réglages du système (Settings sur iPhone et iPad, System Settings sur Mac), pas les réglages de Triva.")
        case .unknown:
            String(localized: "La dictée n'a pas pu démarrer. Réessaie.", comment: "Message sous la barre de saisie quand la dictée a échoué pour une raison inconnue. « Dictée » = saisie du texte à la voix.")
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
