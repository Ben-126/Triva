//
//  SearchFailureProgress.swift
//  Triva
//
//  W30 (iPhone de Ben, 08/12) : question longue en mode Approfondie, iPhone verrouillé tout de suite. L'activité en
//  direct finissait sur « La recherche n'a pas abouti » alors qu'en rouvrant l'app la réponse était là, avec ses sources.
//
//  Cause : un échec du moteur ou du réseau pendant que l'app est en arrière-plan (appareil verrouillé) finit l'échange
//  `.failed` (`ChatViewModel.fail`), et l'activité affiche l'étape d'ÉCHEC. Or le texte déjà rédigé et ses sources sont
//  gardés et enregistrés (`persistAnswer`) sans le statut : relue, la réponse paraît complète. Ce qu'a vécu la recherche,
//  c'est une SUSPENSION par le système (Apple Intelligence limité en arrière-plan, réseau coupé à la suspension, clé du
//  trousseau illisible appareil verrouillé…), pas une question impossible.
//
//  Règle (pure, testée) : l'événement final que reçoit l'activité pour un échec.
//  - une annulation (`CancellationError`, `URLError.cancelled`), où que l'app soit : « interrompue » ;
//  - app en arrière-plan ou appareil verrouillé : « interrompue », sauf les échecs qui ne doivent RIEN à la suspension
//    (contenu trop long, garde-fous, refus, langue non prise en charge, accord pour l'IA cloud) ;
//  - app active et appareil déverrouillé : « échec », comme avant.
//  Le statut du message, le bandeau et le texte affiché dans l'app ne changent pas : seule l'étape de l'activité.
//

import Foundation
#if os(iOS)
import UIKit
#endif

nonisolated enum SearchFailureProgress {
    /// L'événement final de l'activité en direct pour un échange qui échoue sur `error`.
    static func terminalEvent(for error: any Error, isAppActive: Bool, isDeviceLocked: Bool) -> SearchProgressEvent {
        if isCancellation(error) { return .interrupted }
        let suspended = !isAppActive || isDeviceLocked
        guard suspended, !isUnrelatedToSuspension(error) else { return .failed }
        return .interrupted
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    /// Échecs qui se reproduiraient à l'identique app active et appareil déverrouillé : ils restent des échecs.
    private static func isUnrelatedToSuspension(_ error: any Error) -> Bool {
        if error is CloudAIConsentError { return true }
        if let cause = error as? AppleIntelligenceGenerationError {
            switch cause {
            case .contextWindowExceeded, .guardrailViolation, .refusal, .unsupportedLanguage: return true
            case .rateLimited, .timeout: return false
            }
        }
        return false
    }
}

/// L'app est-elle au premier plan ? Sur Mac (rien n'est suspendu) et sous les tests unitaires : toujours oui.
@MainActor
enum AppForegroundState {
    static var isActive: Bool {
        #if os(iOS)
        if TrivaTestHost.isHostingUnitTests() { return true }
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }
}
