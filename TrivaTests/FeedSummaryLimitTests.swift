//
//  FeedSummaryLimitTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 03/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// elDiario.es met l'article ENTIER dans `<description>` (relevé du 2026-12-03 : 1 600 à
/// 21 000 caractères, médiane 5 000 à 8 000 selon la rubrique), là où les autres flux
/// donnent un résumé de 130 à 490 caractères. Triva cite un extrait, jamais l'article : la
/// source déclare donc une longueur maximale d'extrait (`FeedSource.summaryLimit`).
@Suite("Extrait : longueur maximale")
struct FeedSummaryLimitTests {
    private func rss(description: String) -> Data {
        Data("""
        <rss><channel><item><title>Titre</title><link>https://exemple.test/a</link>
        <description><![CDATA[\(description)]]></description></item></channel></rss>
        """.utf8)
    }

    private func summary(_ description: String, limit: Int?) throws -> String? {
        try FeedParser.items(from: rss(description: description), summaryLimit: limit).first?.summary
    }

    @Test("sans limite, l'extrait est gardé en entier (comportement d'origine de toutes les sources)")
    func noLimit() throws {
        let long = String(repeating: "mot ", count: 500)
        let kept = try #require(try summary(long, limit: nil))
        #expect(kept == String(repeating: "mot ", count: 500).trimmingCharacters(in: .whitespaces))
    }

    @Test("un extrait plus court que la limite n'est pas touché")
    func shortSummaryUntouched() throws {
        #expect(try summary("Un résumé court.", limit: 300) == "Un résumé court.")
        #expect(try summary(String(repeating: "a", count: 300), limit: 300)?.count == 300)
    }

    @Test("un extrait trop long est coupé à la fin du dernier mot entier avant la limite, sans points de suspension")
    func cutAtWordBoundary() throws {
        let text = "Alpha bravo charlie delta echo foxtrot golf hotel"
        // Limite 20 : « Alpha bravo charlie » fait 19 caractères ; le mot suivant ne tient pas.
        #expect(try summary(text, limit: 20) == "Alpha bravo charlie")
        // La limite tombe pile sur la fin d'un mot.
        #expect(try summary(text, limit: 11) == "Alpha bravo")
    }

    @Test("un seul mot plus long que la limite est coupé net")
    func singleLongWord() throws {
        #expect(try summary(String(repeating: "x", count: 50), limit: 10) == String(repeating: "x", count: 10))
    }

    @Test("la limite s'applique au texte brut : balises retirées et entités décodées d'abord")
    func appliesToPlainText() throws {
        let html = "<p><img src=\"https://a.test/i.jpg\"></p><div class=\"subtitles\"><p>La multinacional publica un modelo</p></div><p>c&oacute;piale ahora mismo</p>"
        #expect(try summary(html, limit: 40) == "La multinacional publica un modelo")
        #expect(try summary(html, limit: 400) == "La multinacional publica un modelo cópiale ahora mismo")
    }

    @Test("les accents et les caractères composés comptent pour un caractère chacun")
    func countsCharacters() throws {
        #expect(try summary("ééééé ééééé ééééé", limit: 11) == "ééééé ééééé")
    }

    @Test("l'auteur et le titre ne sont jamais coupés")
    func titleUntouched() throws {
        let data = Data("""
        <rss xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><item>
        <title>\(String(repeating: "Titre ", count: 40))</title><link>https://exemple.test/a</link>
        <dc:creator>Prénom Nom</dc:creator>
        <description>\(String(repeating: "mot ", count: 200))</description></item></channel></rss>
        """.utf8)
        let item = try #require(try FeedParser.items(from: data, summaryLimit: 50).first)
        #expect(item.title == String(repeating: "Titre ", count: 40).trimmingCharacters(in: .whitespaces))
        #expect(item.author == "Prénom Nom")
        #expect((item.summary?.count ?? 0) <= 50)
    }
}

@Suite("Catalogue : extrait limité")
struct DiscoverSummaryLimitCatalogTests {
    @Test("seul elDiario.es, dont le flux contient l'article entier, a une limite d'extrait")
    func onlyElDiarioIsLimited() {
        let limited = DiscoverFeedCatalog.allSources.filter { $0.summaryLimit != nil }
        #expect(!limited.isEmpty)
        #expect(limited.allSatisfy { $0.name == "elDiario.es" })
        #expect(limited.allSatisfy { ($0.summaryLimit ?? 0) > 0 && ($0.summaryLimit ?? 0) <= 500 })
    }

    @Test("toute source sous licence non commerciale limite son extrait")
    func nonCommercialSourcesAreLimited() {
        let nonCommercial = DiscoverFeedCatalog.allSources.filter(\.isNonCommercialLicence)
        #expect(!nonCommercial.isEmpty)
        for source in nonCommercial {
            #expect(source.summaryLimit != nil, "\(source.id)")
        }
    }
}

/// Les flux espagnols (elDiario.es) écrivent leurs accents en entités nommées dans le CDATA
/// (`c&oacute;piale`) : sans table complète, Découvrir afficherait « c&oacute;piale ».
@Suite("Texte de flux : entités nommées latines")
struct FeedTextLatinEntitiesTests {
    @Test("les voyelles accentuées, ñ et la ponctuation espagnole sont décodées")
    func spanishEntities() {
        let raw = "c&oacute;piale &aacute;&eacute;&iacute;&oacute;&uacute; &Aacute;&Eacute;&Iacute;&Oacute;&Uacute; ma&ntilde;ana &Ntilde; &iquest;qu&eacute;? &iexcl;s&iacute;! &uuml;"
        #expect(FeedText.plain(raw) == "cópiale áéíóú ÁÉÍÓÚ mañana Ñ ¿qué? ¡sí! ü")
    }

    @Test("les lettres accentuées françaises restent décodées")
    func frenchEntities() {
        #expect(FeedText.plain("&agrave; &egrave; &ecirc; &ocirc; &ccedil; &icirc; &ucirc; &euml;") == "à è ê ô ç î û ë")
    }

    @Test("une entité inconnue reste visible telle quelle (jamais un caractère inventé)")
    func unknownEntityStays() {
        #expect(FeedText.plain("a &inconnue; b") == "a &inconnue; b")
    }
}
