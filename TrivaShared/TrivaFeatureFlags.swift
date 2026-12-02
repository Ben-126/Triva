//
//  TrivaFeatureFlags.swift
//  TrivaShared
//
//  Chantier 2.1 (mission A) : interrupteurs de fonctions codées mais pas encore branchées.
//

import Foundation

nonisolated enum TrivaFeatureFlags {
    /// Saisie vocale (chantier 2.7) : micro dans la barre de saisie, route `.newQuestion(.voice)` qui démarre la dictée,
    /// section « Voix » des Réglages. Branchée (mission E). Faux : le micro est caché et `.voice` ouvre le clavier.
    static let voiceInput = true
}
