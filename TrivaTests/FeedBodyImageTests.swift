//
//  FeedBodyImageTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 03/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// Numerama et Frandroid ne déclarent plus leurs images que dans le corps HTML
/// (`<img>` dans `content:encoded`), relevé du 2026-12-03 : 15 articles sur 15 sans `media:*`.
/// Ces tests couvrent la lecture de cette image, réservée aux sources qui l'autorisent.
private enum BodyImageFixtures {
    /// Structure réelle de Numerama (CDATA, `<img>` en tête du corps, `&` brut dans l'adresse).
    static let numerama = """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"
      xmlns:media="http://search.yahoo.com/mrss/" xmlns:dc="http://purl.org/dc/elements/1.1/">
    <channel><title>Numerama</title>
    <item><title>Un article</title>
    <link>https://www.numerama.com/tech/1-un-article.html</link>
    <pubDate>Thu, 03 Dec 2026 09:00:00 +0000</pubDate>
    <description><![CDATA[Le résumé fourni.]]></description>
    <content:encoded><![CDATA[<p><img width="1200" height="675" src="https://img.numerama.com/a.png?resize=1200,675&key=42bc7ee5" alt="" /></p><p>Le corps entier de l'article, à ne jamais garder.</p>]]></content:encoded>
    </item></channel></rss>
    """

    static func item(body: String, extra: String = "", link: String = "https://www.numerama.com/tech/1-article.html") -> String {
        """
        <rss xmlns:content="http://purl.org/rss/1.0/modules/content/" xmlns:media="http://search.yahoo.com/mrss/">
        <channel><item><title>Un article</title><link>\(link)</link>\(extra)
        <content:encoded><![CDATA[\(body)]]></content:encoded></item></channel></rss>
        """
    }
}

@Suite("Image du corps HTML : extraction")
struct FeedBodyImageExtractionTests {
    @Test("la première image du corps est choisie, guillemets simples ou doubles")
    func firstImage() {
        #expect(FeedBodyImage.firstSource(in: "<p><img src=\"https://a.test/1.jpg\"><img src=\"https://a.test/2.jpg\">")
                == "https://a.test/1.jpg")
        #expect(FeedBodyImage.firstSource(in: "<IMG class='x' SRC='https://a.test/3.jpg' />") == "https://a.test/3.jpg")
    }

    @Test("aucune balise img : rien")
    func noImage() {
        #expect(FeedBodyImage.firstSource(in: "<p>Du texte sans image</p>") == nil)
        #expect(FeedBodyImage.firstSource(in: "") == nil)
        // « <imgx> » n'est pas une balise img.
        #expect(FeedBodyImage.firstSource(in: "<imgx src=\"https://a.test/1.jpg\">") == nil)
    }

    @Test("un pixel de suivi 1×1 (ou de 2 pixels au plus) est sauté, l'image suivante est prise")
    func trackingPixelIsSkipped() {
        let html = """
        <img src="https://track.test/p.gif" width="1" height="1">\
        <img src="https://track.test/q.gif" width="2" height="2">\
        <img src="https://track.test/r.gif" height="0">\
        <img src="https://a.test/vraie.jpg" width="1200" height="675">
        """
        #expect(FeedBodyImage.firstSource(in: html) == "https://a.test/vraie.jpg")
        #expect(FeedBodyImage.firstSource(in: "<img src=\"https://track.test/p.gif\" width=\"1\" height=\"1\">") == nil)
    }

    @Test("une image intégrée en data: ou sans adresse est sautée ; data-src sert quand src manque")
    func unusableSources() {
        #expect(FeedBodyImage.firstSource(in: "<img src=\"data:image/gif;base64,R0lGOD\"><img src=\"https://a.test/ok.jpg\">")
                == "https://a.test/ok.jpg")
        #expect(FeedBodyImage.firstSource(in: "<img alt=\"sans source\"><img data-src=\"https://a.test/lazy.jpg\">")
                == "https://a.test/lazy.jpg")
    }

    @Test("un corps très long n'est analysé que sur sa première partie")
    func longBodyIsBounded() {
        let filler = String(repeating: "x", count: FeedBodyImage.maximumBodyLength)
        #expect(FeedBodyImage.firstSource(in: filler + "<img src=\"https://a.test/loin.jpg\">") == nil)
    }
}

@Suite("Image du corps HTML : adresse")
struct FeedBodyImageResolutionTests {
    private let base = "https://www.numerama.com/tech/1-article.html"

    @Test("une adresse https absolue reste telle quelle, entités décodées")
    func absolute() {
        #expect(FeedBodyImage.resolved("https://img.test/a.png?resize=1200,675&amp;key=42", relativeTo: base)
                == "https://img.test/a.png?resize=1200,675&key=42")
    }

    @Test("http est refusé, jamais de remontée vers https")
    func httpIsRejected() {
        #expect(FeedBodyImage.resolved("http://img.test/a.png", relativeTo: base) == nil)
    }

    @Test("adresse relative à la racine, au dossier, ou sans protocole")
    func relative() {
        #expect(FeedBodyImage.resolved("/wp-content/a.png", relativeTo: base) == "https://www.numerama.com/wp-content/a.png")
        #expect(FeedBodyImage.resolved("a.png", relativeTo: base) == "https://www.numerama.com/tech/a.png")
        #expect(FeedBodyImage.resolved("//cdn.test/a.png", relativeTo: base) == "https://cdn.test/a.png")
    }

    @Test("adresse relative sans article https pour la résoudre : rien")
    func relativeWithoutHTTPSBase() {
        #expect(FeedBodyImage.resolved("/a.png", relativeTo: "http://www.numerama.com/x") == nil)
        #expect(FeedBodyImage.resolved("/a.png", relativeTo: "") == nil)
    }

    @Test("schémas dangereux ou vides : rien")
    func unsafeSchemes() {
        for raw in ["", "   ", "javascript:alert(1)", "data:image/png;base64,AAAA", "file:///etc/passwd", "ftp://a.test/a.png"] {
            #expect(FeedBodyImage.resolved(raw, relativeTo: base) == nil)
        }
    }
}

@Suite("FeedParser : image du corps")
struct FeedParserBodyImageTests {
    private func items(_ xml: String, bodyImage: Bool) throws -> [FeedItem] {
        try FeedParser.items(from: Data(xml.utf8), bodyImage: bodyImage)
    }

    @Test("sans l'indicateur de la source, l'image du corps n'est jamais lue (comportement d'origine)")
    func offByDefault() throws {
        #expect(try items(BodyImageFixtures.numerama, bodyImage: false).first?.imageURL == nil)
        let viaDefault = try FeedParser.items(from: Data(BodyImageFixtures.numerama.utf8))
        #expect(viaDefault.first?.imageURL == nil)
    }

    @Test("avec l'indicateur, la première image du corps devient la vignette, adresse intacte")
    func onWhenAllowed() throws {
        let item = try #require(try items(BodyImageFixtures.numerama, bodyImage: true).first)
        #expect(item.imageURL == "https://img.numerama.com/a.png?resize=1200,675&key=42bc7ee5")
        // Le corps n'est toujours pas gardé : le résumé reste celui du flux.
        #expect(item.summary == "Le résumé fourni.")
    }

    @Test("une image déclarée par le flux (media:content) l'emporte sur celle du corps")
    func declaredImageWins() throws {
        let xml = BodyImageFixtures.item(
            body: "<img src=\"https://a.test/corps.jpg\">",
            extra: "<media:content url=\"https://a.test/declaree.jpg\" medium=\"image\"/>"
        )
        #expect(try items(xml, bodyImage: true).first?.imageURL == "https://a.test/declaree.jpg")
    }

    @Test("adresse relative : résolue avec le lien de l'article, même si content:encoded précède le lien")
    func relativeUsesArticleLink() throws {
        let xml = """
        <rss xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel><item><title>T</title>
        <content:encoded><![CDATA[<img src="/uploads/a.png">]]></content:encoded>
        <link>https://www.frandroid.com/android/1-article</link></item></channel></rss>
        """
        #expect(try items(xml, bodyImage: true).first?.imageURL == "https://www.frandroid.com/uploads/a.png")
    }

    @Test("image en http : pas de vignette")
    func httpImageIsDropped() throws {
        let xml = BodyImageFixtures.item(body: "<img src=\"http://a.test/clair.jpg\">")
        #expect(try items(xml, bodyImage: true).first?.imageURL == nil)
    }

    @Test("pixel de suivi : sauté, la vraie image est prise")
    func trackingPixel() throws {
        let xml = BodyImageFixtures.item(
            body: "<img src=\"https://t.test/p.gif\" width=\"1\" height=\"1\"><img src=\"https://a.test/vraie.jpg\">"
        )
        #expect(try items(xml, bodyImage: true).first?.imageURL == "https://a.test/vraie.jpg")
    }

    @Test("corps échappé en XML (&lt;img&gt;) : lu comme le CDATA, entités de l'adresse décodées")
    func escapedBody() throws {
        let xml = """
        <rss xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel><item><title>T</title>
        <link>https://www.numerama.com/a</link>
        <content:encoded>&lt;img src="https://a.test/i.png?x=1&amp;amp;y=2"&gt;</content:encoded></item></channel></rss>
        """
        #expect(try items(xml, bodyImage: true).first?.imageURL == "https://a.test/i.png?x=1&y=2")
    }

    @Test("Atom : le <content> de type html est lu seulement avec l'indicateur")
    func atomContent() throws {
        let atom = """
        <feed xmlns="http://www.w3.org/2005/Atom"><entry><title>T</title>
        <link rel="alternate" href="https://exemple.test/a"/>
        <content type="html">&lt;img src="https://a.test/atom.jpg"&gt;</content></entry></feed>
        """
        #expect(try items(atom, bodyImage: true).first?.imageURL == "https://a.test/atom.jpg")
        #expect(try items(atom, bodyImage: false).first?.imageURL == nil)
    }

    @Test("le corps d'un article ne déborde pas sur le suivant, et un article sans image reste sans image")
    func eachItemKeepsItsOwnImage() throws {
        let xml = """
        <rss xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel>
        <item><title>A</title><link>https://www.numerama.com/a</link>
        <content:encoded><![CDATA[<img src="https://a.test/a.jpg">]]></content:encoded></item>
        <item><title>B</title><link>https://www.numerama.com/b</link>
        <content:encoded><![CDATA[<p>Rien</p>]]></content:encoded></item>
        </channel></rss>
        """
        #expect(try items(xml, bodyImage: true).map(\.imageURL) == ["https://a.test/a.jpg", nil])
    }
}

@Suite("Catalogue : images du corps")
struct DiscoverBodyImageCatalogTests {
    @Test("seules Numerama et Frandroid lisent l'image du corps (une décision par source, pas de repli global)")
    func onlyAllowedSources() {
        let enabled = Set(DiscoverFeedCatalog.allSources.filter(\.usesBodyImage).map(\.name))
        #expect(enabled == ["Numerama", "Frandroid"])
    }

    @Test("une source sans droit sur ses images n'a jamais l'indicateur")
    func neverWithoutThumbnailRights() {
        #expect(DiscoverFeedCatalog.allSources.allSatisfy { !$0.usesBodyImage || $0.usesThumbnails })
    }

    @Test("Billboard Español et les sources Penske Media ne lisent pas l'image du corps (conditions PMC § 14)")
    func pmcIsExcluded() {
        let pmc = DiscoverFeedCatalog.allSources.filter { $0.termsURL.host() == "pmc.com" }
        #expect(!pmc.isEmpty)
        #expect(pmc.allSatisfy { !$0.usesBodyImage })
    }
}
