//
//  ChatViewModel+ErrorMessages.swift
//  Triva
//
//  Created by ben podrojsky on 04/11/2026.
//

import Foundation

// Sorti tel quel de `ChatViewModel.swift` (mission RI2), qui dépassait 800 lignes.
extension ChatViewModel {
    // MARK: - Messages d'erreur

    /// Erreur en français clair pour les cas connus ; sinon
    /// `String(describing:)` (un nom brut mais réel vaut mieux qu'un message
    /// inventé). Les erreurs des moteurs et du cloud ne sont JAMAIS
    /// interpolées : leur `generationFailed(description:)` peut porter le
    /// texte brut d'un serveur BYOK — pour un fournisseur « Personnalisé », un
    /// serveur quelconque, qui pourrait renvoyer l'en-tête
    /// `Authorization: Bearer <clé>` dans son JSON d'erreur. Messages fixes ;
    /// seuls y entrent le nom du fournisseur (celui des Réglages) et un statut
    /// HTTP, jamais un texte venu du réseau.
    ///
    /// Appareil verrouillé (Siri, Raccourcis sur un écran verrouillé) : une clé illisible (`LockedDeviceError`) et les
    /// pannes de moteur qui ne s'expliquent que par le verrou (Apple Intelligence indisponible, modèle local qui ne
    /// démarre pas) disent « Déverrouille ton appareil » au lieu de « pas de clé » ou d'un message technique.
    /// `isDeviceLocked` n'est lu que pour ces pannes ambiguës.
    static func userFacingMessage(for error: Error, isDeviceLocked: @autoclosure () -> Bool = DeviceLock.isLocked) -> String {
        if error is LockedDeviceError { return DeviceLock.invitation }
        if isAmbiguousEngineFailure(error), isDeviceLocked() { return DeviceLock.invitation }
        // Recherche web : une clé illisible n'est pas « aucune source n'a répondu » quand l'appareil est verrouillé (mission F2).
        // Hors ligne, la connexion reste la première chose à dire.
        if let chainError = error as? WebSearchChainError, !chainError.isDeviceOffline, chainError.hasUnreadableKey,
           isDeviceLocked() { return DeviceLock.invitation }
        return pipelineMessage(for: error)
            ?? engineMessage(for: error)
            ?? cloudMessage(for: error)
            ?? String(describing: error)
    }

    /// Pannes d'un moteur local qu'un appareil verrouillé suffit à expliquer : on ne sait pas dire laquelle, l'appareil
    /// verrouillé est la seule cause que l'utilisateur peut lever.
    private static func isAmbiguousEngineFailure(_ error: Error) -> Bool {
        if let resolverError = error as? ActiveAIProviderResolverError {
            if case .appleIntelligenceUnavailable = resolverError { return true }
            return false
        }
        if let appleError = error as? AppleIntelligenceError {
            switch appleError {
            case .generationFailed, .deviceNotEligible, .appleIntelligenceNotEnabled, .unavailableForOtherReason: return true
            case .modelNotReady: return false
            }
        }
        if let mlxError = error as? MLXProviderError {
            switch mlxError {
            case .generationFailed, .modelNotLoaded, .unavailableInBackground: return true
            case .simulatorUnsupported, .downloadFailed: return false
            }
        }
        return false
    }

    private static func pipelineMessage(for error: Error) -> String? {
        if error is CloudAIConsentError {
            return CloudAIConsentText.blocked
        }
        if let chainError = error as? WebSearchChainError {
            // Texte fixe, sans le détail des sources : `SearchKeyInvitation` dit le reste. Appareil
            // hors ligne : le texte parle de la connexion, et il n'y a pas d'invitation.
            return chainError.userFacingMessage
        }
        if let resolverError = error as? ActiveAIProviderResolverError {
            return resolverMessage(for: resolverError)
        }
        if let failoverError = error as? FailoverError {
            switch failoverError {
            case .noInstancesConfigured:
                return String(localized: "Aucune instance de recherche n'est configurée.", comment: "Message d'erreur affiché sous la conversation.")
            case .allInstancesUnavailable:
                return String(localized: "Aucune instance de recherche n'a répondu. Réessaie dans un instant.", comment: "Message d'erreur affiché sous la conversation.")
            }
        }
        if error is ChatViewModelError {
            return String(localized: "Le moteur IA n'a renvoyé aucune réponse. Réessaie.", comment: "Message d'erreur affiché sous la conversation. « moteur » = moteur d'IA (Apple Intelligence, modèle local ou clé API).")
        }
        if let sessionError = error as? SearchSessionError {
            // `switch` exhaustif : un nouveau cas exigera son propre message.
            switch sessionError {
            case .sessionEnded:
                // Fenêtre fermée ou moteur changé en pleine génération (voir `SearchSessionError`).
                return String(localized: "Réponse interrompue : la fenêtre a été fermée ou le moteur IA a changé.", comment: "Message d'erreur affiché sous la conversation. « moteur » = moteur d'IA (Apple Intelligence, modèle local ou clé API).")
            }
        }
        if let historyError = error as? ChatHistoryStoreError {
            return historyError.userFacingMessage
        }
        if let favoritesError = error as? FavoritesStoreError {
            return favoritesError.userFacingMessage
        }
        return nil
    }

    private static func resolverMessage(for error: ActiveAIProviderResolverError) -> String {
        switch error {
        case .noEngineSelected:
            return String(localized: "Aucun moteur IA sélectionné. Choisis-en un dans les Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système. « moteur » = moteur d'IA (Apple Intelligence, modèle local ou clé API).")
        case .appleIntelligenceUnavailable:
            return String(localized: "Apple Intelligence n'est pas disponible sur cet appareil.", comment: "Message d'erreur affiché sous la conversation.")
        case .noMLXModelSelected:
            return String(localized: "Aucun modèle local choisi. Sélectionne un modèle MLX dans les Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système. MLX = modèles d'IA locaux, nom à ne pas traduire.")
        case .mlxModelNotInCatalog:
            return String(localized: "Le modèle local choisi n'est plus disponible. Choisis-en un autre dans les Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système.")
        case .noCloudSelectionStored:
            return String(localized: "Aucun fournisseur configuré. Va dans Réglages pour en choisir un.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système.")
        case .cloudSelectionUnresolvable:
            return String(localized: "Le fournisseur choisi n'est plus disponible. Vérifie tes Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système.")
        }
    }

    /// Moteurs sur l'appareil (bug 6) : sans ces cas, un échec affichait
    /// « generationFailed(description: …) ». Une cause TYPÉE par
    /// `AppleIntelligenceProvider.mapGenerationError` (contexte dépassé,
    /// garde-fous, refus, débit, langue, délai) porte son propre message.
    /// `generationFailed` ne reste que pour une cause non classée — et pour
    /// MLX, qui n'a rien de plus à distinguer (voir
    /// `MLXProvider.mapGenerationError`) : message neutre qui cite la cause la
    /// plus fréquente. Jamais d'analyse de la description.
    private static func engineMessage(for error: Error) -> String? {
        if let generationError = error as? AppleIntelligenceGenerationError {
            return generationError.userFacingMessage
        }
        if let appleError = error as? AppleIntelligenceError {
            switch appleError {
            case .generationFailed:
                return String(localized: "Apple Intelligence n'a pas pu répondre. Si la conversation est longue, commence-en une nouvelle.", comment: "Message d'erreur affiché sous la conversation.")
            case .modelNotReady:
                return String(localized: "Apple Intelligence se prépare encore sur cet appareil. Réessaie dans quelques minutes.", comment: "Message d'erreur affiché sous la conversation.")
            case .deviceNotEligible, .appleIntelligenceNotEnabled, .unavailableForOtherReason:
                return String(localized: "Apple Intelligence n'est pas disponible sur cet appareil.", comment: "Message d'erreur affiché sous la conversation.")
            }
        }
        if let mlxError = error as? MLXProviderError {
            switch mlxError {
            case .simulatorUnsupported:
                // Garde-fou anti-crash de `MLXProvider` (Metal absent du Simulateur).
                return String(localized: "Les modèles locaux (MLX) ne fonctionnent pas sur le Simulateur — teste sur un appareil réel.", comment: "Message d'erreur affiché sous la conversation. MLX = modèles d'IA locaux, nom à ne pas traduire. « Simulateur » = le simulateur d'appareils de Xcode.")
            case .generationFailed, .modelNotLoaded:
                return String(localized: "Le modèle local n'a pas pu répondre. Si la conversation est longue, commence-en une nouvelle.", comment: "Message d'erreur affiché sous la conversation.")
            case .unavailableInBackground:
                return HeadlessForegroundFallback.refusedMessage
            case .downloadFailed:
                return String(localized: "Le téléchargement du modèle local a échoué. Vérifie ta connexion et réessaie.", comment: "Message d'erreur affiché sous la conversation.")
            }
        }
        return nil
    }

    /// Cloud (bug 6) : une cause TYPÉE (`providerFailure` — clé refusée,
    /// débit, contexte, panne, réseau, requête refusée) porte un message qui
    /// nomme le fournisseur (`CloudProviderFailure.userFacingMessage`).
    /// `generationFailed` = cause non classée (réponse illisible, clé
    /// inaccessible) : message neutre qui n'accuse pas la clé d'emblée mais la
    /// garde en piste, cause la plus probable en BYOK.
    /// Clé ABSENTE : cas typé, message précis. `switch` exhaustifs : un
    /// nouveau cas exigera son message.
    private static func cloudMessage(for error: Error) -> String? {
        let missingKey = String(localized: "Aucune clé API n'est enregistrée pour ce fournisseur. Ajoute-la dans les Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système. « clé API » = clé personnelle d'un fournisseur d'IA.")
        let neutral = String(localized: "Le fournisseur IA n'a pas pu répondre. Réessaie dans un instant ; si ça continue, vérifie ta clé API dans les Réglages.", comment: "Message d'erreur affiché sous la conversation. « Réglages » = l'écran de réglages de Triva, pas l'app Réglages du système. « clé API » = clé personnelle d'un fournisseur d'IA.")
        if let openAIError = error as? OpenAICompatibleProviderError {
            switch openAIError {
            case .missingAPIKey: return missingKey
            case .providerFailure(let provider, let reason): return reason.userFacingMessage(provider: provider)
            case .generationFailed: return neutral
            }
        }
        if let byokError = error as? CloudBYOKError {
            switch byokError {
            case .missingAPIKey: return missingKey
            case .providerFailure(let provider, let reason): return reason.userFacingMessage(provider: provider)
            case .generationFailed: return neutral
            }
        }
        if let perplexityError = error as? PerplexityAgentError {
            // Déjà des messages français fixes (`LocalizedError`).
            return perplexityError.errorDescription ?? neutral
        }
        return nil
    }
}
