//
//  SystemVoiceLaunch.swift
//  Triva
//
//  Chantier 2.7 (mission E) : quand une route du système (Centre de contrôle, bouton Action, Siri, Raccourcis)
//  demande « Question à la voix », la fenêtre démarre-t-elle la dictée ? Règle pure, testée cas par cas.
//

import Foundation

nonisolated enum SystemVoiceLaunch {
    /// Vrai seulement si la route demande la voix, si la dictée est branchée (`TrivaFeatureFlags.voiceInput`) ET si la
    /// Recherche affiche vraiment la barre de saisie. Sans moteur prêt, l'écran explique quoi configurer : un texte
    /// dicté irait dans un brouillon invisible.
    static func shouldStartDictation(for kind: ComposerEntryKind, voiceEnabled: Bool, setupReady: Bool) -> Bool {
        kind == .voice && voiceEnabled && setupReady
    }
}
