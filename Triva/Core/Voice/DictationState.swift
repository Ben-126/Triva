//
//  DictationState.swift
//  Triva
//
//  Spec 2.7 (voix), §2 : états et événements de la dictée. Données pures.
//

import Foundation

/// Étape de la dictée, du point de vue de l'interface.
nonisolated enum DictationState: Equatable, Sendable {
    case idle
    /// Autorisation du micro en cours de demande (premier toucher seulement).
    case requestingPermission
    /// Modèle de reconnaissance en préparation ; `progress` entre 0 et 1, `nil` tant qu'on ne le connaît pas.
    case preparingModel(progress: Double?)
    /// Micro ouvert. `partial` : le morceau provisoire en cours (les finaux sont dans le brouillon).
    case listening(partial: String)
    /// Arrêt demandé : on attend les derniers résultats du système.
    case finishing
    case failed(DictationFailure)

    /// Vrai de la demande d'autorisation jusqu'à la fin des derniers résultats.
    var isActive: Bool {
        switch self {
        case .requestingPermission, .preparingModel, .listening, .finishing: true
        case .idle, .failed: false
        }
    }

    var isListening: Bool {
        if case .listening = self { return true }
        return false
    }

    /// L'erreur, seulement dans l'état d'échec.
    var failure: DictationFailure? {
        if case .failed(let failure) = self { return failure }
        return nil
    }
}

/// Raison d'une fin automatique, calculée par `DictationEndpointPolicy`.
nonisolated enum DictationEndpointReason: Equatable, Sendable {
    /// 2,5 s sans nouveau résultat une fois qu'il y a du texte.
    case silenceAfterSpeech
    /// 8 s sans aucune parole.
    case noSpeech
    /// 60 s au total.
    case maxDuration
}

/// Ce qui peut arriver pendant une dictée.
nonisolated enum DictationEvent: Equatable, Sendable {
    case startRequested
    case permissionGranted
    case modelProgress(Double)
    case modelReady
    case partialText(String)
    case stopRequested
    case endpointReached(DictationEndpointReason)
    /// Le flux de résultats est terminé.
    case finished
    case failed(DictationFailure)
    /// L'utilisateur a pris connaissance de l'erreur.
    case dismissed
}
