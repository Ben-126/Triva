//
//  LegalLinks.swift
//  Triva
//
//  Mission C3 (audit légal, constats 1, 5, 9).
//

import Foundation

/// Adresses et libellés des pages légales de Triva : UN seul fichier, pour que changer l'hébergement
/// (activation de GitHub Pages, domaine propre) ne demande de toucher qu'ici.
nonisolated enum LegalLinks {
    /// Base des pages publiques.
    // À VALIDER : URL définitive après activation de GitHub Pages
    static let baseURL = URL(string: "https://ben-126.github.io/Triva/")!

    /// Adresse de contact pour « Signaler un problème » (choisie par Ben le 2026-11-17, la même que
    /// dans les pages légales publiques). Si elle était vidée, le signalement ouvrirait la page
    /// d'assistance, jamais un e-mail adressé à personne.
    static let supportEmail = "benpodro@gmail.com"

    /// Les quatre pages publiques ouvertes depuis les Réglages.
    enum Page: String, CaseIterable, Sendable {
        case privacy
        case terms
        case legalNotice
        case support

        /// Nom de fichier publié (`docs/*.md` du dépôt, rendus en `.html` par GitHub Pages).
        var path: String {
            switch self {
            case .privacy: "confidentialite.html"
            case .terms: "conditions.html"
            case .legalNotice: "mentions-legales.html"
            case .support: "assistance.html"
            }
        }
    }

    static func url(for page: Page, base: URL = baseURL) -> URL {
        base.appending(path: page.path)
    }

    /// Destination de « Signaler un problème » : un e-mail préparé si l'adresse de support est
    /// définie, sinon la page d'assistance. Rien de la conversation n'est joint (B.3) : le corps ne
    /// contient que la consigne, l'utilisateur colle lui-même ce qu'il veut.
    static func reportDestination(supportEmail: String = supportEmail, base: URL = baseURL) -> URL {
        let address = supportEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return url(for: .support, base: base) }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [
            URLQueryItem(name: "subject", value: AboutText.reportMailSubject),
            URLQueryItem(name: "body", value: AboutText.reportMailBody),
        ]
        return components.url ?? url(for: .support, base: base)
    }
}

/// Textes de la section « À propos et mentions légales » (`textes/ecrans.md`, section E, et B.3).
nonisolated enum AboutText {
    // Validé par Ben le 2026-11-18 (texte légal) — tous les libellés de cette énumération.
    static let header = String(
        localized: "À propos et mentions légales",
        comment: "LÉGAL — En-tête de la dernière section des Réglages de Triva (confidentialité, conditions, mentions légales, licences)."
    )

    static let privacyTitle = String(
        localized: "Confidentialité",
        comment: "LÉGAL — Titre de la ligne qui ouvre la page de confidentialité (politique de protection des données)."
    )
    static let privacySubtitle = String(
        localized: "Ce qui reste sur ton appareil, ce qui part et vers qui",
        comment: "LÉGAL — Sous-titre de la ligne Confidentialité des Réglages. Tutoiement voulu."
    )
    static let termsTitle = String(
        localized: "Conditions d'utilisation",
        comment: "LÉGAL — Titre de la ligne qui ouvre la page des conditions d'utilisation de l'app."
    )
    static let termsSubtitle = String(
        localized: "Les règles pour utiliser Triva",
        comment: "LÉGAL — Sous-titre de la ligne Conditions d'utilisation des Réglages."
    )
    static let legalNoticeTitle = String(
        localized: "Mentions légales",
        comment: "LÉGAL — Titre de la ligne qui ouvre la page des mentions légales (identité de l'éditeur, obligation légale française)."
    )
    static let legalNoticeSubtitle = String(
        localized: "Qui publie Triva",
        comment: "LÉGAL — Sous-titre de la ligne Mentions légales des Réglages."
    )
    static let licensesTitle = String(
        localized: "Licences et attributions",
        comment: "LÉGAL — Titre de la ligne qui ouvre la liste des licences des logiciels libres, modèles et sources de données utilisés."
    )
    static let licensesSubtitle = String(
        localized: "Logiciels libres, modèles et sources de données",
        comment: "LÉGAL — Sous-titre de la ligne Licences et attributions des Réglages. « modèles » = modèles d'IA."
    )
    static let supportTitle = String(
        localized: "Assistance",
        comment: "LÉGAL — Titre de la ligne qui ouvre la page d'aide et de contact (support)."
    )
    static let supportSubtitle = String(
        localized: "Questions fréquentes et contact",
        comment: "LÉGAL — Sous-titre de la ligne Assistance des Réglages."
    )
    static let reportTitle = String(
        localized: "Signaler un problème",
        comment: "LÉGAL — Titre de la ligne qui prépare un e-mail pour signaler une réponse de l'IA."
    )
    static let reportSubtitle = String(
        localized: "Une réponse fausse, choquante ou dangereuse",
        comment: "LÉGAL — Sous-titre de la ligne Signaler un problème des Réglages."
    )
    static let footer = String(
        localized: "Triva est publiée par [Nom de l'éditeur]. Triva n'a ni serveur, ni compte, ni publicité.",
        comment: "LÉGAL — Pied de la section À propos. « [Nom de l'éditeur] » est un emplacement à remplacer avant la publication : traduire le texte entre crochets, sans retirer les crochets."
    )

    static let reportMailSubject = String(
        localized: "Triva : signaler une réponse",
        comment: "LÉGAL — Objet de l'e-mail préparé par « Signaler un problème »."
    )
    static let reportMailBody = String(
        localized: "Décris le problème (réponse fausse, choquante, dangereuse…). Tu peux coller la question et la réponse si tu veux : rien n'est ajouté sans toi.",
        comment: "LÉGAL — Corps de l'e-mail préparé par « Signaler un problème » : consigne à l'utilisateur. Tutoiement voulu."
    )

    /// « Version {version} ({build}) ».
    static func versionLine(version: String, build: String) -> String {
        String(
            localized: "Version \(version) (\(build))",
            comment: "Ligne de version dans les Réglages. Premier espace réservé : numéro de version (ex. 1.0). Second : numéro de build (ex. 42)."
        )
    }

    /// Version lue dans le `Info.plist` ; « — » si une clé manque (jamais un texte inventé).
    static func versionLine(bundle: Bundle = .main) -> String {
        let info = bundle.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "—"
        let build = info["CFBundleVersion"] as? String ?? "—"
        return versionLine(version: version, build: build)
    }
}
