//
//  DiscoverTopic.swift
//  Triva
//
//  Created by ben podrojsky on 19/09/2026.
//

import Foundation

/// Les 5 sujets de contenu tendance, identiques à `websitesForTopic`
/// de la version web d'origine — la liste de sujets elle-même n'est
/// pas une décision produit à reprendre, seule sa source de données change (des flux
/// RSS/Atom, plus des recherches SearXNG).
nonisolated enum DiscoverTopic: String, CaseIterable, Sendable, Equatable, Hashable, Codable {
    case tech
    case finance
    case art
    case sports
    case entertainment
}

/// Langue de contenu Discover : français, anglais ou espagnol (décision de Ben, mission 1.8 pour
/// le français et l'anglais, puis 02/12/2026 pour l'espagnol : un jeu de flux par sujet et par
/// langue, pas de couverture multilingue complète). Toute autre langue retombe sur l'anglais.
nonisolated enum DiscoverLanguage: String, Sendable, CaseIterable, Equatable {
    case french = "fr"
    case english = "en"
    case spanish = "es"

    /// Sélectionne la langue de contenu à partir de la locale système : français ou espagnol
    /// si l'appareil est réglé dans l'une de ces langues (quel que soit le pays : `es_MX`,
    /// `es-419`, `fr_CA`), anglais dans tous les autres cas (repli comme le système, voir
    /// `DiscoverFeedCatalog.fallbackLanguage(for:)`).
    static func preferred(for locale: Locale) -> DiscoverLanguage {
        switch locale.language.languageCode?.identifier {
        case Locale.LanguageCode.french.identifier: .french
        case Locale.LanguageCode.spanish.identifier: .spanish
        default: .english
        }
    }

    /// Langue de contenu de l'appareil. `Locale.preferredLanguages`, jamais
    /// `Locale.current` : sans localisation française dans le projet, cette
    /// dernière peut valoir l'anglais sur un appareil réglé en français (voir
    /// `AnswerExcerpt.swift`).
    static func device(preferredLanguages: [String] = Locale.preferredLanguages) -> DiscoverLanguage {
        preferred(for: Locale(identifier: preferredLanguages.first ?? "en"))
    }
}

/// Un sujet complet du catalogue Discover : libellé + SF Symbol pour l'UI. Les flux qui
/// l'alimentent, par langue, sont dans `DiscoverFeedCatalog` (avec ce qui justifie chacun).
nonisolated struct DiscoverTopicDefinition: Sendable, Equatable, Identifiable {
    let topic: DiscoverTopic
    let title: String
    let systemImage: String

    var id: String { topic.rawValue }

    /// Flux de ce sujet pour `language`, avec repli sur l'anglais si la première n'en a aucun
    /// (voir `DiscoverFeedCatalog.resolvedSources`).
    func resolvedSources(for language: DiscoverLanguage) -> (sources: [FeedSource], isFallback: Bool) {
        DiscoverFeedCatalog.resolvedSources(for: topic, language: language)
    }

    /// Vrai si les articles de ce sujet ne sont pas dans la langue de l'appareil, faute de
    /// flux utilisable dans celle-ci : la vue le dit plutôt que de laisser croire à un défaut.
    func usesOtherLanguage(than language: DiscoverLanguage) -> Bool {
        resolvedSources(for: language).isFallback
    }
}

/// Catalogue statique des 5 sujets Discover (les flux sont dans `DiscoverFeedCatalog`).
nonisolated enum DiscoverTopicCatalog {
    static let all: [DiscoverTopicDefinition] = [
        DiscoverTopicDefinition(topic: .tech, title: String(localized: "Tech", comment: "Nom d'un sujet d'actualité de l'écran Découvrir : technologie et numérique. Aussi le texte de sa puce de filtre."), systemImage: "cpu"),
        DiscoverTopicDefinition(topic: .finance, title: String(localized: "Finance", comment: "Nom d'un sujet d'actualité de l'écran Découvrir : économie et argent. Aussi le texte de sa puce de filtre."), systemImage: "chart.line.uptrend.xyaxis"),
        DiscoverTopicDefinition(topic: .art, title: String(localized: "Art & Culture", comment: "Nom d'un sujet d'actualité de l'écran Découvrir : arts, expositions, livres, spectacles. Aussi le texte de sa puce de filtre."), systemImage: "paintpalette"),
        DiscoverTopicDefinition(topic: .sports, title: String(localized: "Sport", comment: "Nom d'un sujet d'actualité de l'écran Découvrir : actualité sportive. Aussi le texte de sa puce de filtre."), systemImage: "sportscourt"),
        DiscoverTopicDefinition(topic: .entertainment, title: String(localized: "Divertissement", comment: "Nom d'un sujet d'actualité de l'écran Découvrir : cinéma, séries, musique, jeux. Aussi le texte de sa puce de filtre."), systemImage: "film"),
    ]
}
