//
//  DiscoverSpanishTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 03/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// Découvrir en espagnol (V2, décision de Ben du 02/12) : choix de la langue `es`, repli
/// anglais pour une langue non gérée, un flux espagnol (en espagnol) pour chaque sujet.
@MainActor
@Suite("Discover — espagnol")
struct DiscoverSpanishTests {
    // MARK: Choix de la langue

    @Test("une locale espagnole sélectionne l'espagnol, quel que soit le pays")
    func spanishLocales() {
        for identifier in ["es_ES", "es_MX", "es-419", "es_AR", "es"] {
            #expect(DiscoverLanguage.preferred(for: Locale(identifier: identifier)) == .spanish, "\(identifier)")
        }
        #expect(DiscoverLanguage.spanish.rawValue == "es")
    }

    @Test("le français et l'anglais restent inchangés")
    func frenchAndEnglishUnchanged() {
        #expect(DiscoverLanguage.preferred(for: Locale(identifier: "fr_FR")) == .french)
        #expect(DiscoverLanguage.preferred(for: Locale(identifier: "fr_CA")) == .french)
        #expect(DiscoverLanguage.preferred(for: Locale(identifier: "en_US")) == .english)
    }

    @Test("une langue non gérée retombe sur l'anglais, comme le système")
    func unsupportedLanguageFallsBackToEnglish() {
        for identifier in ["de_DE", "ja_JP", "pt_BR", "it_IT", "ca_ES", "zh_Hans_CN"] {
            #expect(DiscoverLanguage.preferred(for: Locale(identifier: identifier)) == .english, "\(identifier)")
        }
    }

    @Test("la langue de l'appareil suit la première langue préférée, espagnol compris")
    func deviceLanguage() {
        #expect(DiscoverLanguage.device(preferredLanguages: ["es-ES", "en-US"]) == .spanish)
        #expect(DiscoverLanguage.device(preferredLanguages: ["es-419"]) == .spanish)
        #expect(DiscoverLanguage.device(preferredLanguages: ["en-US", "es-ES"]) == .english)
        #expect(DiscoverLanguage.device(preferredLanguages: ["pt-PT", "es-ES"]) == .english)
        #expect(DiscoverLanguage.device(preferredLanguages: []) == .english)
    }

    @Test("les trois langues sont connues, chacune avec son code")
    func allLanguages() {
        #expect(DiscoverLanguage.allCases.map(\.rawValue) == ["fr", "en", "es"])
    }

    // MARK: Catalogue

    @Test("chaque sujet a au moins un flux espagnol propre, sans repli")
    func everyTopicHasASpanishFeed() {
        for topic in DiscoverTopic.allCases {
            let own = DiscoverFeedCatalog.sources(for: topic, language: .spanish)
            #expect(!own.isEmpty, "\(topic) n'a aucun flux espagnol")
            let resolved = DiscoverFeedCatalog.resolvedSources(for: topic, language: .spanish)
            #expect(!resolved.isFallback, "\(topic) retombe sur une autre langue")
            #expect(resolved.sources == own)
        }
    }

    @Test("aucun sujet espagnol ne reprend un flux d'une autre langue")
    func spanishFeedsAreOwn() {
        let others = DiscoverTopic.allCases.flatMap { topic in
            [DiscoverLanguage.french, .english].flatMap { DiscoverFeedCatalog.sources(for: topic, language: $0) }
        }
        let otherURLs = Set(others.map(\.url))
        for topic in DiscoverTopic.allCases {
            for source in DiscoverFeedCatalog.sources(for: topic, language: .spanish) {
                #expect(!otherURLs.contains(source.url), "\(source.id) est aussi un flux fr ou en")
            }
        }
    }

    @Test("aucun sujet n'utilise l'autre langue sur un appareil espagnol")
    func noLanguageNoteInSpanish() {
        for definition in DiscoverTopicCatalog.all {
            #expect(!definition.usesOtherLanguage(than: .spanish), "\(definition.topic)")
        }
    }

    @Test("chaque sujet espagnol a au moins deux sources (le sport : deux flux d'un seul média)")
    func everyTopicHasTwoSources() {
        for topic in DiscoverTopic.allCases {
            let own = DiscoverFeedCatalog.sources(for: topic, language: .spanish)
            #expect(own.count >= 2, "\(topic) : \(own.count) source(s)")
        }
        #expect(DiscoverFeedCatalog.sources(for: .tech, language: .spanish).count == 2)
        #expect(DiscoverFeedCatalog.sources(for: .finance, language: .spanish).count == 2)
        #expect(DiscoverFeedCatalog.sources(for: .art, language: .spanish).count == 3)
        #expect(DiscoverFeedCatalog.sources(for: .entertainment, language: .spanish).count == 3)
        // Sport : ESPN Deportes seulement (aucun autre média espagnol n'autorise la reprise).
        let sports = DiscoverFeedCatalog.sources(for: .sports, language: .spanish)
        #expect(sports.count == 2)
        #expect(Set(sports.map(\.name)) == ["ESPN Deportes"])
    }

    @Test("les flux espagnols : éditeurs, règles de reprise et images de chacun")
    func spanishPublishersAndTheirRules() {
        let spanish = DiscoverTopic.allCases.flatMap { DiscoverFeedCatalog.sources(for: $0, language: .spanish) }
        #expect(Set(spanish.map(\.name)) == [
            "The Conversation", "ESPN Deportes", "Billboard Español", "elDiario.es",
        ])
        for source in spanish {
            let withoutImages = ["The Conversation", "elDiario.es", "Billboard Español"].contains(source.name)
            #expect(source.usesThumbnails == !withoutImages, "\(source.id)")
            // The Conversation et elDiario.es gardent l'IA ; ESPN Deportes et Billboard Español non (2026-12-09).
            let withoutAI = ["ESPN Deportes", "Billboard Español"].contains(source.name)
            #expect(source.allowsAIUse == !withoutAI, "\(source.id)")
            #expect(!source.usesBodyImage, "\(source.id)")
        }
        let conversation = spanish.filter { $0.name == "The Conversation" }
        #expect(conversation.allSatisfy { $0.url.path.hasPrefix("/es/") && $0.url.path.hasSuffix("/articles.atom") })
        #expect(conversation.allSatisfy { $0.termsURL.absoluteString == "https://theconversation.com/es/republishing-guidelines" })
        let espn = spanish.filter { $0.name == "ESPN Deportes" }
        #expect(espn.allSatisfy { $0.url.host() == "espndeportes.espn.com" })
        #expect(espn.allSatisfy { $0.termsURL.absoluteString == "https://www.espn.com/espn/news/story?page=rssinfo" })
        let billboard = spanish.filter { $0.name == "Billboard Español" }
        #expect(billboard.allSatisfy { $0.termsURL.absoluteString == "https://pmc.com/terms-of-use" })
        let elDiario = spanish.filter { $0.name == "elDiario.es" }
        #expect(elDiario.count == 6)
        #expect(elDiario.allSatisfy { $0.url.host() == "www.eldiario.es" && $0.url.path.hasPrefix("/rss/") })
        #expect(elDiario.allSatisfy { $0.summaryLimit == DiscoverFeedCatalog.elDiarioSummaryLimit })
        // Agencia SINC retirée le 2026-12-08 (décision de Ben).
        #expect(!spanish.contains { $0.url.host()?.contains("agenciasinc") == true })
    }

    @Test("un même flux n'alimente jamais deux sujets (aucun article en double entre les sections)")
    func noFeedSharedBetweenTopics() {
        let urls = DiscoverTopic.allCases.flatMap { DiscoverFeedCatalog.sources(for: $0, language: .spanish) }.map(\.url)
        #expect(Set(urls).count == urls.count)
    }

    @Test("les éditeurs dont les conditions n'autorisent pas la reprise ne sont pas dans les flux espagnols")
    func excludedSpanishPublishersAreAbsent() {
        let excluded = [
            "xataka.com", "genbeta.com", "hipertextual.com", "muycomputer.com", "infobae.com",
            "maldita.es", "europapress.es", "lavanguardia.com", "elpais.com",
            "rtve.es", "dw.com", "bbc.co", "rollingstone.com",
        ]
        for topic in DiscoverTopic.allCases {
            for source in DiscoverFeedCatalog.sources(for: topic, language: .spanish) {
                let host = source.url.host() ?? ""
                #expect(!excluded.contains { host.contains($0) }, "\(source.id) : éditeur exclu (\(host))")
            }
        }
    }

    // MARK: Repli

    @Test("le repli d'une langue sans flux pour un sujet est l'anglais")
    func fallbackLanguageIsEnglish() {
        #expect(DiscoverFeedCatalog.fallbackLanguage(for: .spanish) == .english)
        #expect(DiscoverFeedCatalog.fallbackLanguage(for: .french) == .english)
        #expect(DiscoverFeedCatalog.fallbackLanguage(for: .english) == .english)
    }

    @Test("un sujet espagnol vide prend les flux anglais, jamais les français, et le signale")
    func emptySpanishTopicFallsBackToEnglish() {
        let resolved = DiscoverFeedCatalog.resolvedSources(for: .sports, language: .spanish) { topic, language in
            language == .spanish ? [] : DiscoverFeedCatalog.sources(for: topic, language: language)
        }
        #expect(resolved.isFallback)
        #expect(resolved.sources == DiscoverFeedCatalog.sources(for: .sports, language: .english))
    }

    @Test("un sujet anglais sans flux n'a pas de repli : il n'y a rien de plus proche")
    func englishHasNoFallback() {
        let resolved = DiscoverFeedCatalog.resolvedSources(for: .tech, language: .english) { _, _ in [] }
        #expect(!resolved.isFallback)
        #expect(resolved.sources.isEmpty)
    }

    @Test("le sport en français reste en repli anglais (pas de flux sport français)")
    func frenchSportsStillFallsBackToEnglish() {
        let resolved = DiscoverFeedCatalog.resolvedSources(for: .sports, language: .french)
        #expect(resolved.isFallback)
        #expect(resolved.sources == DiscoverFeedCatalog.sources(for: .sports, language: .english))
    }

    // MARK: Service

    @Test("un appareil en espagnol planifie les flux espagnols, pas les anglais")
    func servicePlansSpanishFeeds() {
        let service = makeService(fetcher: StubFeedFetcher())
        let plan = service.plannedFeeds(language: .spanish)
        let expected = DiscoverTopic.allCases.flatMap { DiscoverFeedCatalog.sources(for: $0, language: .spanish) }
        #expect(Set(plan.map(\.source.id)) == Set(expected.map(\.id)))
        #expect(plan.count == expected.count)
    }

    @Test("le cache disque d'espagnol a son propre fichier")
    func cacheFileIsPerLanguage() {
        let files = DiscoverLanguage.allCases.map { DiscoverDiskCache(language: $0).fileURL.lastPathComponent }
        #expect(files == ["discover-fr.json", "discover-en.json", "discover-es.json"])
    }
}
