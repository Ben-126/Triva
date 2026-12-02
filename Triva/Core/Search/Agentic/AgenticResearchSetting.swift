//
//  AgenticResearchSetting.swift
//  Triva
//
//  Created by ben podrojsky on 26/11/2026.
//

import Foundation

/// Règle d'allumage de la recherche menée par l'IA (tâche 2.4), décision M5 de Ben (2026-12-02), d'après le banc
/// du 2026-12-02 : le mode **Fiable** la garde TOUJOURS allumée, en DEBUG comme en Release (80 % des duels gagnés
/// au juge, au prix d'environ 14 s contre 8 s ; Ben accepte l'attente). **Rapide** et **Approfondie** restent sur
/// la recherche classique. Elle ne concerne de toute façon qu'Apple Intelligence (`SearchSession.usesAgenticResearch`),
/// et se replie d'elle-même sur la recherche classique en cas d'échec de l'enquête.
///
/// En DEBUG seulement, l'argument de lancement `-research.agentic YES` (domaine volatil de `UserDefaults`, rien
/// n'est persisté, sur le modèle de `-debug.simulatePrivateCloud`) force aussi les autres modes, pour les essais.
/// Aucun réglage visible : aucun texte nouveau. Retour en arrière : faire rendre `false` au cas `.reliable`.
nonisolated enum AgenticResearchSetting {
    static let defaultsKey = "research.agentic"

    /// Mode lu dans les réglages standard.
    static func isEnabled(for mode: ResponseMode) -> Bool { isEnabled(for: mode, in: .standard) }

    /// `defaults` injectable pour les tests.
    static func isEnabled(for mode: ResponseMode, in defaults: UserDefaults) -> Bool {
        switch mode {
        case .reliable:
            return true
        case .quick, .deep:
            return isForcedForTrials(in: defaults)
        }
    }

    /// Argument de lancement de débogage : faux hors DEBUG, quoi que contienne `defaults`.
    private static func isForcedForTrials(in defaults: UserDefaults) -> Bool {
        #if DEBUG
        defaults.bool(forKey: defaultsKey)
        #else
        false
        #endif
    }
}
