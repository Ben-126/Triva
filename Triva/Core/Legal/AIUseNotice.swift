//
//  AIUseNotice.swift
//  Triva
//
//  Mission C3 (audit légal, constats 9 et 10 ; AI Act art. 50(1)).
//

import Foundation

/// Mémoire de l'écran « Triva répond avec une IA » : affiché UNE fois, avant la première question.
/// Un seul drapeau `UserDefaults`, lu par `@AppStorage` dans la racine et par les tests UI (qui le
/// posent par argument de lancement pour ne pas être bloqués par l'écran).
nonisolated enum AIUseNoticeStore {
    static let defaultsKey = "legal.aiNotice.acknowledged"

    static func isAcknowledged(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: defaultsKey)
    }

    static func acknowledge(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: defaultsKey)
    }
}

/// Textes de l'information IA (`textes/ecrans.md`, section B).
nonisolated enum AIUseNoticeText {
    // Validé par Ben le 2026-11-18 (texte légal) — tous les textes de cette énumération.
    static let title = String(
        localized: "Triva répond avec une IA",
        comment: "LÉGAL — Titre de l'écran d'information affiché une fois, avant la première question. IA = intelligence artificielle."
    )
    static let what = String(
        localized: "Triva cherche sur le web, puis une intelligence artificielle rédige la réponse à partir des sources trouvées.",
        comment: "LÉGAL — Écran d'information IA : explique comment Triva produit une réponse."
    )
    static let errors = String(
        localized: "Une IA peut se tromper, mal comprendre une source ou inventer un détail. Vérifie les sources citées avant de t'y fier.",
        comment: "LÉGAL — Écran d'information IA : avertissement sur les erreurs possibles. Tutoiement voulu."
    )
    static let advice = String(
        localized: "Ce n'est pas un avis médical, juridique ou financier. Pour ces sujets, demande à un professionnel.",
        comment: "LÉGAL — Écran d'information IA : la réponse ne remplace pas un professionnel. Tutoiement voulu."
    )
    /// Le badge n'est pas toujours en haut : quand la place manque, il passe dans la barre de saisie,
    /// réduit à son icône. Et « sur l'appareil » n'empêche pas la question de partir aux moteurs de recherche :
    /// le badge dit seulement si une IA en ligne est utilisée (V2 O4).
    static let engine = String(
        localized: "Le badge du moteur indique toujours quel moteur d'IA répond et si ta question est envoyée à une IA en ligne.",
        comment: "LÉGAL — Écran d'information IA : explique le badge. « moteur » = moteur d'IA (le modèle qui écrit la réponse), pas un moteur de recherche."
    )
    static let continueLabel = String(
        localized: "J'ai compris",
        comment: "Bouton de l'écran d'information IA pour continuer (« j'ai compris »). IA = intelligence artificielle."
    )

    /// Avertissement permanent sous chaque réponse (B.2).
    static let footer = String(
        localized: "Réponse générée par IA. Elle peut contenir des erreurs : vérifie les sources. Pas un avis médical, juridique ou financier.",
        comment: "LÉGAL — Avertissement permanent affiché sous chaque réponse. IA = intelligence artificielle. Tutoiement voulu."
    )
    /// Version courte, quand la place manque (très grand texte).
    static let footerShort = String(
        localized: "Générée par IA, peut se tromper. Vérifie les sources.",
        comment: "LÉGAL — Version courte de l'avertissement sous chaque réponse, quand la place manque. IA = intelligence artificielle."
    )
}
