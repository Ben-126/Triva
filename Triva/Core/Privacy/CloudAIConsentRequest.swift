//
//  CloudAIConsentRequest.swift
//  Triva
//
//  Created by ben podrojsky on 14/11/2026.
//

import Foundation

/// Lignes ajoutées à l'écran selon le fournisseur (textes `consent.cloud.extra.*`).
nonisolated enum CloudAIConsentExtra: Sendable, Equatable {
    case webSearch, media, openRouter, deepSeek, gemini, custom
}

/// Tout ce que l'écran de consentement doit afficher pour UN fournisseur. Valeur pure.
nonisolated struct CloudAIConsentRequest: Identifiable, Sendable, Equatable {
    let providerID: String
    /// `displayName` exact (tableau A.4 de `ecrans.md`).
    let displayName: String
    /// Nom d'hôte, pour un fournisseur personnalisé seulement.
    let host: String?
    let privacyURL: URL?
    let termsURL: URL?
    let extras: [CloudAIConsentExtra]

    var id: String { providerID }

    /// Titre : pour un fournisseur personnalisé, « Nom (hôte) ».
    var titleName: String {
        guard let host else { return displayName }
        return "\(displayName) (\(host))"
    }
}

/// Fabrique des demandes : table du tableau A.4 (vérifié le 2026-11-14).
nonisolated enum CloudAIConsentCatalog {
    static let claudeProviderID = "claude"

    private struct Links {
        let privacy: String
        let terms: String?
    }

    private static let links: [String: Links] = [
        "openai": Links(privacy: "https://openai.com/policies/eu-privacy-policy/", terms: "https://openai.com/policies/"),
        claudeProviderID: Links(privacy: "https://www.anthropic.com/legal/privacy", terms: nil),
        "gemini": Links(privacy: "https://policies.google.com/privacy", terms: "https://ai.google.dev/gemini-api/terms"),
        "perplexity": Links(privacy: "https://www.perplexity.ai/hub/legal/privacy-notice", terms: nil),
        "groq": Links(privacy: "https://groq.com/privacy-policy", terms: nil),
        "openrouter": Links(privacy: "https://openrouter.ai/privacy", terms: nil),
        "mistral": Links(privacy: "https://legal.mistral.ai/terms/privacy-policy", terms: nil),
        "deepseek": Links(privacy: "https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html", terms: nil),
        "xai": Links(privacy: "https://x.ai/legal/privacy-policy", terms: nil),
        "together": Links(privacy: "https://www.together.ai/privacy", terms: nil),
        "fireworks": Links(privacy: "https://fireworks.ai/privacy-policy", terms: nil),
        "cerebras": Links(privacy: "https://www.cerebras.ai/privacy-policy", terms: nil)
    ]

    /// `nil` si `providerID` est inconnu (ni Claude, ni catalogue, ni personnalisé fourni).
    /// `@MainActor` : `CloudProviderCatalog` est isolé au main actor (défaut du projet).
    @MainActor
    static func request(providerID: String, customPresets: [CloudProviderPreset]) -> CloudAIConsentRequest? {
        var extras: [CloudAIConsentExtra] = []
        if CloudWebSearchService(providerID: providerID) != nil { extras.append(.webSearch) }
        extras.append(.media)

        if providerID == claudeProviderID {
            return make(providerID, "Claude", host: nil, extras: extras)
        }
        if let preset = CloudProviderCatalog.presets.first(where: { $0.id == providerID }) {
            switch providerID {
            case "openrouter": extras.append(.openRouter)
            case "deepseek": extras.append(.deepSeek)
            case "gemini": extras.append(.gemini)
            default: break
            }
            return make(providerID, preset.displayName, host: nil, extras: extras)
        }
        if let custom = customPresets.first(where: { $0.id == providerID }) {
            extras.append(.custom)
            return make(providerID, custom.displayName, host: custom.baseURL.host(), extras: extras)
        }
        return nil
    }

    private static func make(
        _ providerID: String, _ name: String, host: String?, extras: [CloudAIConsentExtra]
    ) -> CloudAIConsentRequest {
        let known = links[providerID]
        return CloudAIConsentRequest(
            providerID: providerID,
            displayName: name,
            host: host,
            privacyURL: known.flatMap { URL(string: $0.privacy) },
            termsURL: known?.terms.flatMap { URL(string: $0) },
            extras: extras
        )
    }
}

/// Textes de `textes/ecrans.md` section A (FR). Chaque texte est localisé par `String(localized:)` :
/// la clé est le texte français, et les traductions vivent dans le String Catalog de l'app. Les
/// commentaires « LÉGAL — » signalent un texte légal : sa traduction doit être relue par une personne.
// Validé par Ben le 2026-11-18 (texte légal) — tout ce qui suit.
nonisolated enum CloudAIConsentText {
    static func title(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "Envoyer tes questions à \(r.titleName)\u{00A0}?",
            comment: "LÉGAL — Titre de l'écran de consentement avant l'envoi des questions à un fournisseur d'IA en ligne. L'espace réservé est le nom du fournisseur, parfois suivi de son adresse entre parenthèses. Tutoiement voulu."
        )
    }
    static func intro(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "Avec ce moteur, c'est \(r.displayName) qui écrit les réponses. Pour ça, Triva lui envoie\u{00A0}:",
            comment: "LÉGAL — Introduction de la liste de ce qui est envoyé au fournisseur. « moteur » = moteur d'IA (le modèle qui écrit la réponse). L'espace réservé est le nom du fournisseur. La phrase se termine par deux-points : une liste suit."
        )
    }
    static let items = [
        String(
            localized: "ta question\u{00A0};",
            comment: "LÉGAL — Premier élément de la liste de ce qui est envoyé au fournisseur d'IA. Se termine par un point-virgule."
        ),
        String(
            localized: "les messages précédents de la conversation en cours\u{00A0};",
            comment: "LÉGAL — Deuxième élément de la liste de ce qui est envoyé au fournisseur d'IA. Se termine par un point-virgule."
        ),
        String(
            localized: "des extraits des pages trouvées sur le web\u{00A0};",
            comment: "LÉGAL — Troisième élément de la liste de ce qui est envoyé au fournisseur d'IA. Se termine par un point-virgule."
        ),
        // Validé par Ben le 2026-11-18 (texte légal) — texte A.1 (ecrans.md) : règle PDF de la décision Q3.
        String(
            localized: "le texte des fichiers que tu joins et leur nom (pour une image\u{00A0}: le texte lu dedans et, si Apple Intelligence est activée, sa description, faits sur ton appareil\u{00A0}; l'image elle-même n'est jamais envoyée. Un PDF protégé contre la copie n'est lu que s'il autorise l'extraction pour l'accessibilité\u{00A0}; sinon, il n'est lu par aucun moteur).", // à valider par Ben
            comment: "LÉGAL — Dernier élément de la liste de ce qui est envoyé au fournisseur d'IA : le texte des fichiers joints. « moteur » = moteur d'IA. Tutoiement voulu."
        )
    ]
    static func extra(_ extra: CloudAIConsentExtra, _ r: CloudAIConsentRequest) -> String {
        switch extra {
        case .webSearch:
            String(
                localized: "\(r.displayName) peut aussi utiliser ta question pour chercher sur le web. Ces recherches sont facturées sur ton compte \(r.displayName).",
                comment: "LÉGAL — Information du consentement : le fournisseur d'IA peut lancer des recherches web facturées sur le compte de l'utilisateur. Les deux espaces réservés sont le nom du fournisseur."
            )
        case .media:
            String(
                localized: "Pour les recherches d'images et de vidéos, ta question lui est aussi envoyée pour être reformulée.",
                comment: "LÉGAL — Information du consentement : pour chercher des images et des vidéos, la question est envoyée au fournisseur d'IA pour être reformulée."
            )
        case .openRouter:
            String(
                localized: "OpenRouter transmet ensuite tes données à l'entreprise qui fait tourner le modèle choisi. Chacune a ses propres règles.",
                comment: "LÉGAL — Information du consentement propre à OpenRouter (service qui relaie vers d'autres entreprises d'IA). « OpenRouter » ne se traduit pas."
            )
        case .deepSeek:
            String(
                localized: "Selon sa politique, DeepSeek conserve les données en Chine.",
                comment: "LÉGAL — Information du consentement propre à DeepSeek (fournisseur d'IA). « DeepSeek » ne se traduit pas."
            )
        case .gemini:
            String(
                localized: "Avec une clé gratuite, Google peut utiliser ce que tu envoies pour améliorer ses produits, et des personnes peuvent le relire. N'envoie pas d'informations personnelles.",
                comment: "LÉGAL — Information du consentement propre à Gemini (Google) avec une clé API gratuite. « clé » = clé API. Tutoiement voulu."
            )
        case .custom:
            String(
                localized: "Ce fournisseur a été ajouté par toi. Triva ne le connaît pas : vérifie ses conditions avant d'accepter.",
                comment: "LÉGAL — Information du consentement pour un fournisseur d'IA personnalisé, ajouté par l'utilisateur. Tutoiement voulu."
            )
        }
    }
    static func direct(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "L'envoi part directement de ton appareil vers \(r.displayName), avec ta clé. Triva n'a pas de serveur : ces données ne passent jamais par Triva et Triva ne les voit pas.",
            comment: "LÉGAL — Information du consentement : l'envoi va directement de l'appareil au fournisseur, sans serveur Triva. L'espace réservé est le nom du fournisseur. « clé » = clé API. Tutoiement voulu."
        )
    }
    static func terms(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "\(r.displayName) les traite selon ses propres conditions et sa politique de confidentialité, qui fixent notamment combien de temps elles sont gardées et dans quel pays.",
            comment: "LÉGAL — Information du consentement : le fournisseur traite les données selon ses propres conditions. L'espace réservé est le nom du fournisseur ; « les » = les données envoyées."
        )
    }
    static let minor = String(
        localized: "Si tu as moins de 15 ans, accepte avec un de tes parents.",
        comment: "LÉGAL — Consentement : mineur de moins de 15 ans (seuil de la loi française). Tutoiement voulu."
    )
    static let revoke = String(
        localized: "Tu peux retirer cet accord quand tu veux dans Réglages > Clés API.",
        comment: "LÉGAL — Consentement : où retirer l'accord. « Réglages » = les Réglages de Triva ; « Clés API » = le nom de l'écran des clés API dans les Réglages : utiliser les mêmes noms que dans l'interface traduite. Tutoiement voulu."
    )
    static func privacyLink(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "Politique de confidentialité de \(r.displayName)",
            comment: "LÉGAL — Libellé d'un lien vers la politique de confidentialité du fournisseur d'IA. L'espace réservé est le nom du fournisseur."
        )
    }
    static let termsLink = String(
        localized: "Conditions d'utilisation de l'API",
        comment: "LÉGAL — Libellé d'un lien vers les conditions d'utilisation de l'API du fournisseur d'IA."
    )
    static func noLink(_ r: CloudAIConsentRequest) -> String {
        String(
            localized: "Triva ne connaît pas la politique de confidentialité de ce service. Cherche-la sur le site de \(r.host ?? r.displayName).",
            comment: "LÉGAL — Consentement d'un fournisseur personnalisé sans lien connu. L'espace réservé est l'adresse du site (ou le nom du fournisseur). Tutoiement voulu."
        )
    }
    static let allow = String(
        localized: "Autoriser",
        comment: "LÉGAL — Bouton qui accepte l'envoi des questions au fournisseur d'IA, dans l'écran de consentement."
    )
    static let cancel = String(
        localized: "Annuler",
        comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."
    )
    static let cancelled = String(
        localized: "Rien n'a été envoyé. Tu peux choisir un autre moteur dans les Réglages.",
        comment: "LÉGAL — Message après un refus de consentement. « moteur » = moteur d'IA. « Réglages » = les Réglages de Triva. Tutoiement voulu."
    )
    /// Un envoi bloqué par la porte sans passer par l'écran (accord retiré entre-temps).
    static let blocked = String(
        localized: "Rien n'a été envoyé : tu n'as pas autorisé l'envoi à ce fournisseur. Relance ta question pour être invité à le faire.",
        comment: "LÉGAL — Message quand un envoi est bloqué parce que l'accord a été retiré entre-temps. Tutoiement voulu."
    )

    // Révocation (A.2)
    static let revokeStatus = String(
        localized: "Envoi autorisé",
        comment: "LÉGAL — Statut affiché dans l'écran d'un fournisseur quand l'utilisateur a accepté l'envoi de ses questions."
    )
    static let revokeButton = String(
        localized: "Retirer l'accord",
        comment: "LÉGAL — Bouton qui retire l'accord d'envoi des questions à un fournisseur d'IA."
    )
    static func revokeConfirmTitle(_ name: String) -> String {
        String(
            localized: "Retirer l'accord pour \(name)\u{00A0}?",
            comment: "LÉGAL — Titre de la confirmation pour retirer l'accord. L'espace réservé est le nom du fournisseur."
        )
    }
    static func revokeConfirmBody(_ name: String) -> String {
        String(
            localized: "Triva n'enverra plus rien à \(name) sans te redemander. Ta clé reste enregistrée. Ce que \(name) a déjà reçu dépend de sa politique : Triva ne peut pas l'effacer chez lui.",
            comment: "LÉGAL — Corps de la confirmation pour retirer l'accord. Les deux espaces réservés sont le nom du fournisseur. « clé » = clé API. Tutoiement voulu."
        )
    }
    static let revokeConfirmAction = String(
        localized: "Retirer",
        comment: "LÉGAL — Action courte qui retire un élément d'une liste ou retire un accord. Trois usages : retire une réponse des favoris (balayage et bouton rouge de la confirmation), retire une instance SearXNG (balayage, menu contextuel ; pour une instance par défaut, c'est un masquage réversible), bouton de confirmation qui retire l'accord d'envoi des questions à un fournisseur d'IA. Verbe à l'infinitif."
    )
    static let revokeFooter = String(
        localized: "Avant le premier envoi à un fournisseur, Triva te demande ton accord. Tu peux le retirer ici.",
        comment: "LÉGAL — Pied de l'écran d'un fournisseur : explique le consentement et sa révocation. Tutoiement voulu."
    )
}
