//
//  ComposerPrimaryAction.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §4.1 : le bouton principal de la barre de saisie a quatre états. Quand le brouillon est
//  vide et qu'aucune réponse n'est en cours, il devient micro (comme dans Messages) ; dès qu'il y a du texte, il redevient
//  « Envoyer ». Pendant la dictée, c'est « Arrêter la dictée ». Logique pure, testée cas par cas.
//

import Foundation

nonisolated enum ComposerPrimaryAction: Equatable, CaseIterable, Sendable {
    case send
    /// Arrête la génération de la réponse en cours.
    case stop
    case dictate
    case stopDictation

    /// - Parameters:
    ///   - draftIsEmpty: le brouillon, espaces retirés, est vide.
    ///   - voiceEnabled: la voix est branchée (`TrivaFeatureFlags.voiceInput`) ET un contrôleur de dictée existe.
    ///
    /// Priorité : le micro ouvert doit toujours pouvoir être coupé, donc « Arrêter la dictée » passe avant
    /// « Arrêter la génération » (les deux ne se produisent ensemble que par un démarrage venu du système).
    static func resolve(draftIsEmpty: Bool, isGenerating: Bool, isDictating: Bool, voiceEnabled: Bool) -> ComposerPrimaryAction {
        if voiceEnabled, isDictating { return .stopDictation }
        if isGenerating { return .stop }
        if voiceEnabled, draftIsEmpty { return .dictate }
        return .send
    }

    var isVoiceAction: Bool { self == .dictate || self == .stopDictation }

    var symbolName: String {
        switch self {
        case .send: "arrow.up"
        case .stop, .stopDictation: "stop.fill"
        case .dictate: "mic"
        }
    }

    /// Textes visibles : validés par Ben le 2027-01-01.
    var accessibilityLabel: String {
        switch self {
        case .send: String(localized: "Envoyer", comment: "Libellé VoiceOver du bouton principal de la barre de saisie : envoie la question. Verbe.")
        case .stop: String(localized: "Arrêter la génération", comment: "Interrompt la réponse en cours d'écriture. Deux usages : commande de menu (Mac, iPad, iPhone avec clavier) et libellé VoiceOver du bouton principal pendant que l'IA rédige.")
        case .dictate: String(localized: "Dicter la question", comment: "Démarre ou arrête la dictée vocale de la question dans la barre de saisie. Deux usages : commande de menu (Mac, iPad avec clavier, Maj-Commande-D) et libellé VoiceOver du bouton principal de la barre de saisie quand le champ est vide.")
        case .stopDictation: String(localized: "Arrêter la dictée", comment: "Libellé VoiceOver du bouton principal pendant la dictée : arrête l'écoute.")
        }
    }

    /// `chat.send` reste l'identifiant d'avant pour Envoyer et Arrêter la génération (tests d'interface existants).
    var accessibilityIdentifier: String {
        isVoiceAction ? "chat.dictate" : "chat.send"
    }
}
