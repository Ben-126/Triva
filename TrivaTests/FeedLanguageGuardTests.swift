//
//  FeedLanguageGuardTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 03/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// The Conversation España republie de temps en temps un article resté en anglais (relevé du
/// 2026-12-03 : 6 sur 75 dans les trois flux). `FeedLanguageGuard` écarte ces articles d'un flux
/// qui annonce sa langue, sans toucher aux autres flux.
@MainActor
@Suite("FeedLanguageGuard")
struct FeedLanguageGuardTests {
    private func item(_ title: String, summary: String? = nil) -> FeedItem {
        FeedItem(title: title, link: "https://example.test/a", summary: summary, imageURL: nil, publishedAt: nil)
    }

    private func detector(_ code: String, _ confidence: Double) -> (String) -> FeedLanguageGuard.Detection? {
        { _ in (code, confidence) }
    }

    @Test("sans langue annoncée, tout passe : le français et l'anglais ne sont pas filtrés")
    func noExpectedLanguageAcceptsEverything() {
        let english = item("Voting rights for AI? The research behind an unsettling idea", summary: "If AI ever became conscious, it would acquire moral rights.")
        #expect(FeedLanguageGuard.accepts(english, expected: nil))
        #expect(FeedLanguageGuard.accepts(english, expected: nil, detect: detector("en", 0.99)))
    }

    @Test("un article détecté dans une autre langue de l'app, avec confiance, est écarté")
    func differentKnownLanguageIsRejected() {
        let article = item("Voting rights for AI? The research behind an unsettling idea", summary: "If AI ever became conscious, it would acquire moral rights.")
        #expect(!FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("en", 0.95)))
        #expect(!FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("fr", 0.80)))
        #expect(!FeedLanguageGuard.accepts(article, expected: .french, detect: detector("es", 0.80)))
    }

    @Test("la langue attendue est acceptée")
    func expectedLanguageIsAccepted() {
        let article = item("Los astrónomos presentan el mapa tridimensional más preciso de la Vía Láctea")
        #expect(FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("es", 0.99)))
    }

    @Test("un doute ne coûte pas l'article : confiance faible, langue hors app ou détection impossible")
    func doubtKeepsTheArticle() {
        let article = item("Voting rights for AI? The research behind an unsettling idea")
        #expect(FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("en", 0.69)))
        #expect(FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("ca", 0.99)))
        #expect(FeedLanguageGuard.accepts(article, expected: .spanish, detect: detector("pt", 0.99)))
        #expect(FeedLanguageGuard.accepts(article, expected: .spanish, detect: { _ in nil }))
    }

    @Test("un texte trop court n'est pas analysé")
    func shortTextIsNotAnalysed() {
        let short = item("Oui")
        #expect(FeedLanguageGuard.accepts(short, expected: .spanish, detect: detector("en", 0.99)))
    }

    @Test("le titre et l'extrait sont analysés ensemble, l'extrait est borné")
    func analysedTextCombinesTitleAndSummary() {
        let long = String(repeating: "palabra ", count: 200)
        let text = FeedLanguageGuard.analysedText(of: item("Título", summary: long))
        #expect(text.hasPrefix("Título"))
        #expect(text.count == "Título".count + 2 + FeedLanguageGuard.maximumSummaryLength)
        #expect(FeedLanguageGuard.analysedText(of: item("Solo título")) == "Solo título")
    }

    @Test("le vrai détecteur du système reconnaît un article anglais et un article espagnol")
    func systemDetector() {
        let english = item(
            "Voting rights for AI? The research behind an unsettling idea",
            summary: "If AI ever became conscious, it would acquire moral rights, with huge implications for democracy."
        )
        let spanish = item(
            "Los astrónomos presentan el mapa tridimensional más preciso de la Vía Láctea",
            summary: "La misión Gaia acaba de publicar las conclusiones del mayor conjunto de datos de estrellas."
        )
        #expect(!FeedLanguageGuard.accepts(english, expected: .spanish))
        #expect(FeedLanguageGuard.accepts(spanish, expected: .spanish))
        #expect(FeedLanguageGuard.accepts(english, expected: .english))
    }

    @Test("le service écarte l'article anglais d'une source espagnole, pas d'une source sans langue annoncée")
    func serviceAppliesTheGuard() {
        let english = FeedItem(
            title: "Voting rights for AI? The research behind an unsettling idea", link: "https://example.test/en",
            summary: "If AI ever became conscious, it would acquire moral rights, with huge implications for democracy.",
            imageURL: nil, publishedAt: discoverReferenceNow.addingTimeInterval(-3600)
        )
        let spanish = FeedItem(
            title: "Los astrónomos presentan el mapa tridimensional más preciso de la Vía Láctea", link: "https://example.test/es",
            summary: "La misión Gaia acaba de publicar las conclusiones del mayor conjunto de datos de estrellas.",
            imageURL: nil, publishedAt: discoverReferenceNow.addingTimeInterval(-7200)
        )
        let service = makeService(fetcher: StubFeedFetcher())
        let guarded = DiscoverFeedResult(source: testSource("es", expectedLanguage: .spanish), items: [english, spanish])
        let free = DiscoverFeedResult(source: testSource("libre"), items: [english, spanish])

        #expect(service.articles(for: .tech, from: [guarded]).map(\.url) == ["https://example.test/es"])
        #expect(service.articles(for: .tech, from: [free]).count == 2)
    }

    @Test("seule l'édition espagnole de The Conversation annonce sa langue")
    func onlySpanishConversationDeclaresALanguage() {
        for source in DiscoverFeedCatalog.allSources {
            let expected: DiscoverLanguage? = source.id.hasPrefix("conversation-es-") ? .spanish : nil
            #expect(source.expectedLanguage == expected, "\(source.id)")
        }
    }
}
