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

    /// Textes visibles : « à valider par Ben ».
    var accessibilityLabel: String {
        switch self {
        case .send: "Envoyer"
        case .stop: "Arrêter la génération"
        case .dictate: "Dicter la question"
        case .stopDictation: "Arrêter la dictée"
        }
    }

    /// `chat.send` reste l'identifiant d'avant pour Envoyer et Arrêter la génération (tests d'interface existants).
    var accessibilityIdentifier: String {
        isVoiceAction ? "chat.dictate" : "chat.send"
    }
}
