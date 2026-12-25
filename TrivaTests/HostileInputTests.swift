//
//  HostileInputTests.swift
//  TrivaTests
//
//  Entrées hostiles : page web, texte à marques combinantes, .docx, flux et image distante. Les tests de durée ont une
//  marge large (le code sain prend quelques dizaines de millisecondes, l'ancien plusieurs secondes à minutes).
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Triva

private func duration(_ work: () throws -> Void) rethrows -> Duration {
    let start = ContinuousClock.now
    try work()
    return ContinuousClock.now - start
}

/// Motif répété jusqu'à environ `bytes` octets.
private func filled(_ pattern: String, bytes: Int = 100_000) -> String {
    String(repeating: pattern, count: bytes / pattern.utf8.count)
}

@Suite("Page piégée — extraction en temps linéaire", .serialized)
struct HostilePageExtractionTests {
    static let traps: [String] = [
        "<!--a ", "<title>", "<nav>a ", "<script>a ", "<header>a ", "<form ", "<article ", "<a ", "<a x>aaaa ", "<", "<nav ",
        "<p ", "<input ", "<main ",
    ]

    @Test("Ouvrantes jamais fermées", arguments: traps)
    func unclosed(pattern: String) {
        let html = filled(pattern)
        let elapsed = duration { _ = ScrapeService.extractMainContent(fromHTML: html) }
        #expect(elapsed < .seconds(5))
    }

    @Test("Attribut data- sans guillemet fermant")
    func dataAttribute() {
        let html = "<p data-x=\"" + filled("<")
        let elapsed = duration { _ = ScrapeService.extractMainContent(fromHTML: html) }
        #expect(elapsed < .seconds(5))
    }

    @Test("Beaucoup d'ouvrantes puis une seule fermante ou un seul « > »", arguments: [
        ("<title ", "></title>"), ("<title ", "</title>"), ("<nav ", ">"), ("<a ", "></a>"), ("<header ", ">"),
    ])
    func lateEnd(pattern: String, ending: String) {
        let html = filled(pattern) + ending
        let elapsed = duration { _ = ScrapeService.extractMainContent(fromHTML: html) }
        #expect(elapsed < .seconds(5))
    }

    @Test("2 Mo (le plafond de lecture), accentué", arguments: ["<nav>é ", "é<br>", "é</td>", "<a href=x>é</a> ", "é<b ", "<!--é "])
    func wholePage(pattern: String) {
        let html = filled(pattern, bytes: 2_000_000)
        let elapsed = duration { _ = ScrapeService.extractMainContent(fromHTML: html) }
        #expect(elapsed < .seconds(15))
    }
}

/// « a » suivi de 100 000 accents combinants : un seul « caractère » Swift.
private let giantCharacter = "a" + String(repeating: "\u{301}", count: 100_000)

@Suite("Marques combinantes — plafonds en scalaires")
struct CombiningMarkBudgetTests {
    @Test("Page : premier morceau borné")
    func firstChunk() {
        let chunk = ScrapeService.firstChunk(of: giantCharacter, maxCharacters: 4_000)
        #expect(chunk.unicodeScalars.count <= 16_000)
        #expect(!chunk.isEmpty)
    }

    @Test("Fichier texte : borné et signalé tronqué")
    func textFile() throws {
        let extracted = try AttachmentTextExtractor().extract(data: Data(giantCharacter.utf8), fileName: "a.txt")
        let text = extracted.sections.map(\.text).joined()
        #expect(text.unicodeScalars.count <= 50_000)
        #expect(!text.isEmpty)
        #expect(extracted.isTruncated)
    }

    @Test("Document Word : borné et signalé tronqué")
    func wordFile() throws {
        let data = DocxFixture.make(paragraphs: [giantCharacter, giantCharacter, giantCharacter])
        let content = try DocxTextReader().read(data: data, characterLimit: 12_500)
        #expect(content.text.unicodeScalars.count <= 50_000)
        #expect(!content.text.isEmpty)
        #expect(content.isTruncated)
    }
}

private func attributes(_ count: Int, value: String = "", prefix: String = "a") -> String {
    (0..<count).map { "\(prefix)\($0)=\"\(value)\"" }.joined(separator: " ")
}

/// Entre apostrophes : un « " » égaré avant eux ne se referme jamais.
private let singleQuotedAttributes = (0..<160_000).map { "a\($0)=''" }.joined(separator: " ")

private func wordXML(_ body: String, declaration: String = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#) -> String {
    declaration + #"<w:document xmlns:w="\#(DocxFixture.wordNamespace)"><w:body>"# + body + "</w:body></w:document>"
}

private let paragraph = DocxFixture.paragraph("Bonjour")

@Suite("Document Word — balises à très nombreux attributs")
struct HostileDocxAttributeTests {
    private func expectRefusal(_ data: Data, sourceLocation: SourceLocation = #_sourceLocation) {
        let elapsed = duration {
            #expect(throws: AttachmentExtractionError.invalidDocx, sourceLocation: sourceLocation) {
                try DocxTextReader().read(data: data, characterLimit: 1_000)
            }
        }
        #expect(elapsed < .seconds(5), sourceLocation: sourceLocation)
    }

    @Test("Refusé", arguments: ["", ">", "/>", "<!--"])
    func manyAttributes(value: String) {
        // « < » est interdit dans une valeur : écrit en entité pour rester un XML valide.
        let escaped = value.replacingOccurrences(of: "<", with: "&lt;")
        expectRefusal(DocxFixture.make(body: "<w:p \(attributes(60_000, value: escaped))/>" + paragraph))
    }

    @Test("XML mal formé avant la balise : l'analyse s'arrête à l'erreur", arguments: ["<a \"/>", "<?>", "<? x >", "<?1 >"])
    func malformed(prefix: String) {
        let bomb = "<w:p \(singleQuotedAttributes)/>"
        expectRefusal(DocxFixture.make(body: prefix + bomb + "?>" + paragraph))
    }

    @Test("Déclarations d'espaces de noms comptées aussi")
    func manyNamespaces() {
        expectRefusal(DocxFixture.make(body: "<w:p \(attributes(20_000, value: "u", prefix: "xmlns:a"))/>" + paragraph))
    }

    @Test("Espaces de noms empilés sur des balises imbriquées")
    func nestedNamespaces() {
        let opening = (0..<5).map { "<w:p \(attributes(5_000, value: "u", prefix: "xmlns:p\($0)_"))>" }.joined()
        expectRefusal(DocxFixture.make(body: opening + String(repeating: "</w:p>", count: 5) + paragraph))
    }

    @Test("Des milliers de déclarations répétées (une par image) restent lues")
    func namespacePerPicture() throws {
        let body = String(repeating: #"<w:p xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"/>"#, count: 5_000)
        #expect(try DocxTextReader().read(data: DocxFixture.make(body: body + paragraph), characterLimit: 1_000).text == "Bonjour")
    }

    @Test("UTF-16 : même refus")
    func utf16() {
        let xml = wordXML("<w:p \(attributes(20_000))/>" + paragraph, declaration: #"<?xml version="1.0" encoding="UTF-16"?>"#)
        for encoding in [String.Encoding.utf16, .utf16LittleEndian, .utf16BigEndian] {
            let archive = ZipFixture.build([
                .init(name: "[Content_Types].xml", data: Data(DocxFixture.contentTypes.utf8)),
                .init(name: "word/document.xml", data: xml.data(using: encoding)!),
            ])
            expectRefusal(archive)
        }
    }

    /// L'analyseur lit l'UTF-32 gros-boutiste sans marque d'ordre ni déclaration.
    @Test("UTF-32 sans marque d'ordre : refusé, attributs directs ou cachés dans une entité")
    func utf32() {
        let entity = "<!DOCTYPE d [<!ENTITY e \"<w:p \(attributes(20_000).replacingOccurrences(of: "\"", with: "'"))/>\">]>"
        for xml in [
            wordXML("<w:p \(attributes(60_000))/>" + paragraph, declaration: ""),
            wordXML("&e;&e;" + paragraph, declaration: entity),
        ] {
            expectRefusal(ZipFixture.build([
                .init(name: "[Content_Types].xml", data: Data(DocxFixture.contentTypes.utf8)),
                .init(name: "word/document.xml", data: xml.data(using: .utf32BigEndian)!),
            ]))
        }
    }

    @Test("Encodage qui cacherait les « = » : refusé", arguments: ["UTF-7", "ISO-2022-JP", "IBM037"])
    func exoticEncoding(name: String) {
        let xml = wordXML(paragraph, declaration: "<?xml version=\"1.0\"     encoding = '\(name)'?>")
        expectRefusal(DocxFixture.make(rawDocumentXML: xml))
    }

    @Test("Un très gros attribut et des « = » dans le texte restent lus")
    func legitimate() throws {
        let blob = String(repeating: "QUJD=", count: 200_000)
        let body = "<w:p data=\"\(blob)\"/><!-- \(attributes(20_000)) -->" + DocxFixture.paragraph(String(repeating: "a=", count: 20_000))
        let content = try DocxTextReader().read(data: DocxFixture.make(body: body), characterLimit: 100_000)
        #expect(content.text.hasPrefix("a=a="))
    }

    @Test("Un .docx en UTF-16 reste lu")
    func legitimateUTF16() throws {
        let xml = wordXML(paragraph, declaration: #"<?xml version="1.0" encoding="UTF-16"?>"#)
        let archive = ZipFixture.build([
            .init(name: "[Content_Types].xml", data: Data(DocxFixture.contentTypes.utf8)),
            .init(name: "word/document.xml", data: xml.data(using: .utf16)!),
        ])
        #expect(try DocxTextReader().read(data: archive, characterLimit: 1_000).text == "Bonjour")
    }
}

private func rss(_ itemBody: String = "", prolog: String = #"<?xml version="1.0" encoding="UTF-8"?>"#) -> String {
    prolog + #"<rss version="2.0"><channel><item><title>Titre</title><link>https://exemple.test/a</link>"#
        + itemBody + "</item></channel></rss>"
}

@Suite("Flux piégé — Découvrir", .serialized)
struct HostileFeedTests {
    private func expectRefusal(
        _ xml: String, encoding: String.Encoding = .utf8, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let data = xml.data(using: encoding)!
        let elapsed = duration {
            #expect(throws: FeedParseError.unreadable, sourceLocation: sourceLocation) {
                try FeedParser.items(from: data)
            }
        }
        #expect(elapsed < .seconds(5), sourceLocation: sourceLocation)
    }

    @Test("Balise à très nombreux attributs", arguments: ["", ">"])
    func manyAttributes(value: String) {
        expectRefusal(rss("<x \(attributes(60_000, value: value))/>"))
    }

    @Test("XML mal formé avant la balise : l'analyse s'arrête à l'erreur", arguments: ["<a \"/>", "<?>", "<? x >", "<?1 >"])
    func malformed(prefix: String) {
        expectRefusal(rss(prefix + "<x \(singleQuotedAttributes)/>?>"))
    }

    @Test("Un flux abîmé après un article rend toujours cet article ; « utf8 » sans tiret accepté")
    func brokenOrMisspelled() throws {
        let broken = rss().replacingOccurrences(of: "</channel></rss>", with: "<item><title>&nbsp;</title></item>")
        #expect(try FeedParser.items(from: Data(broken.utf8)).map(\.title) == ["Titre"])
        let misspelled = rss(prolog: #"<?xml version="1.0" encoding="utf8"?>"#)
        #expect(try FeedParser.items(from: Data(misspelled.utf8)).count == 1)
    }

    @Test("Attributs cachés dans une entité du DOCTYPE")
    func entity() {
        let prolog = "<!DOCTYPE rss [<!ENTITY e \"<x \(attributes(60_000).replacingOccurrences(of: "\"", with: "'"))/>\">]>"
        expectRefusal(rss("&e;", prolog: prolog))
    }

    @Test("UTF-32 sans marque d'ordre : attributs directs ou cachés dans une entité")
    func utf32() {
        expectRefusal(rss("<x \(attributes(60_000))/>", prolog: ""), encoding: .utf32BigEndian)
        let prolog = "<!DOCTYPE rss [<!ENTITY e \"<x \(attributes(20_000).replacingOccurrences(of: "\"", with: "'"))/>\">]>"
        expectRefusal(rss("&e;&e;", prolog: prolog), encoding: .utf32BigEndian)
    }

    @Test("Un flux en UTF-16 reste lu", arguments: [String.Encoding.utf16, .utf16LittleEndian, .utf16BigEndian])
    func legitimateUTF16(encoding: String.Encoding) throws {
        let data = try #require(rss(prolog: #"<?xml version="1.0" encoding="UTF-16"?>"#).data(using: encoding))
        #expect(try FeedParser.items(from: data).map(\.title) == ["Titre"])
    }

    @Test("Un article à 60 000 auteurs différents ne coûte pas un temps quadratique")
    func manyAuthors() throws {
        let names = (0..<60_000).map { "auteur \($0)" }
        let xml = rss(names.map { "<dc:creator>\($0)</dc:creator>" }.joined() + "<dc:creator>auteur 0</dc:creator>")
        var author: String?
        let elapsed = try duration { author = try FeedParser.items(from: Data(xml.utf8)).first?.author }
        #expect(elapsed < .seconds(3))
        #expect(author == names.joined(separator: ", "))
    }

    @Test("Attributs par défaut d'un DOCTYPE")
    func attributeList() {
        let declarations = (0..<100).map { "a\($0) CDATA 'v'" }.joined(separator: " ")
        expectRefusal(rss("<x/>", prolog: "<!DOCTYPE rss [<!ATTLIST x \(declarations)>]>"))
    }

    @Test("Espaces de noms empilés sur des balises imbriquées")
    func nestedNamespaces() {
        let opening = (0..<10).map { "<n \(attributes(500, value: "u", prefix: "xmlns:p\($0)_"))>" }.joined()
        expectRefusal(rss(opening + "<e/>" + String(repeating: "</n>", count: 10)))
    }

    @Test("Un espace de noms par article reste lu")
    func namespacePerEntry() throws {
        let content = String(repeating: #"<content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml">a</div></content>"#, count: 500)
        #expect(try FeedParser.items(from: Data(rss(content).utf8)).count == 1)
    }

    @Test("Encodage qui cacherait les « = »")
    func exoticEncoding() {
        expectRefusal(rss(prolog: #"<?xml version="1.0" encoding="UTF-7"?>"#))
    }

    @Test("Flux ordinaires toujours lus : DOCTYPE externe, ISO-8859-1, CDATA, commentaire")
    func legitimate() throws {
        let doctype = #"<?xml version="1.0"?><!DOCTYPE rss PUBLIC "-//Netscape//DTD RSS 0.91//EN" "http://example.test/rss.dtd">"#
        let cdata = "<description><![CDATA[<!ENTITY a \"b\"> \(attributes(5_000))]]></description><!-- \(attributes(5_000)) -->"
        for xml in [rss(prolog: doctype), rss(cdata), rss(prolog: #"<?xml version="1.0" encoding="ISO-8859-1"?>"#)] {
            #expect(try FeedParser.items(from: Data(xml.utf8)).map(\.title) == ["Titre"])
        }
    }

    @Test("Un titre rempli de « < » ne coûte pas un temps quadratique")
    func angleBrackets() {
        let raw = String(repeating: "<", count: 50_000)
        var plain = ""
        let elapsed = duration { plain = FeedText.plain(raw) }
        #expect(elapsed < .seconds(5))
        #expect(plain == raw)
        #expect(FeedText.plain("a <script>b " + raw) == "a")
        #expect(FeedText.plain("<p>a</p> 1 < 2") == "a 1 < 2")
    }
}

@Suite("Réponse arXiv piégée", .serialized)
struct HostileArXivTests {
    private func atom(_ body: String, prolog: String = "") -> Data {
        Data((prolog + #"<feed xmlns="http://www.w3.org/2005/Atom">"# + body + "</feed>").utf8)
    }

    private func expectRefusal(_ data: Data, sourceLocation: SourceLocation = #_sourceLocation) {
        let elapsed = duration {
            #expect(throws: WebSearchError.invalidResponse, sourceLocation: sourceLocation) {
                try ArXivAtomParser.entries(from: data)
            }
        }
        #expect(elapsed < .seconds(5), sourceLocation: sourceLocation)
    }

    @Test("Balise à très nombreux attributs, directe, dans une entité ou après une erreur")
    func manyAttributes() {
        expectRefusal(atom("<x \(attributes(60_000))/>"))
        let entity = "<!DOCTYPE feed [<!ENTITY e \"<x \(attributes(60_000).replacingOccurrences(of: "\"", with: "'"))/>\">]>"
        expectRefusal(atom("&e;", prolog: entity))
        expectRefusal(atom("<a \"/><x \(singleQuotedAttributes)/>"))
    }

    @Test("50 entrées qui redéclarent l'espace de noms arXiv sur chaque balise restent lues")
    func legitimate() throws {
        let namespace = #"xmlns:arxiv="http://arxiv.org/schemas/atom""#
        let entry = "<entry><id>http://arxiv.org/abs/1</id><title>T</title>"
            + ["comment", "journal_ref", "doi", "primary_category"].map { "<arxiv:\($0) \(namespace)>a</arxiv:\($0)>" }.joined()
            + "</entry>"
        #expect(try ArXivAtomParser.entries(from: atom(String(repeating: entry, count: 50))).count == 50)
    }
}

// MARK: - Images

private func bigEndian(_ value: UInt32) -> Data {
    withUnsafeBytes(of: value.bigEndian) { Data($0) }
}

private func pngChunk(_ type: String, _ body: Data) -> Data {
    let tagged = Data(type.utf8) + body
    return bigEndian(UInt32(body.count)) + tagged + bigEndian(ZipFixture.crc32(tagged))
}

/// PNG noire en niveaux de gris, écrite à la main (ImageIO ne sait pas demander l'entrelacement Adam7).
private func grayPNG(side: Int, interlaced: Bool) -> Data {
    let passes = interlaced
        ? [(0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]
        : [(0, 0, 1, 1)]
    let byteCount = passes.reduce(0) { total, pass in
        let width = (side - pass.0 + pass.2 - 1) / pass.2
        let height = (side - pass.1 + pass.3 - 1) / pass.3
        return total + (width > 0 ? height * (width + 1) : 0)
    }
    let header = bigEndian(UInt32(side)) + bigEndian(UInt32(side)) + Data([8, 0, 0, 0, interlaced ? 1 : 0])
    // Enveloppe zlib d'octets nuls : en-tête, DEFLATE, Adler-32 (a = 1, b = longueur modulo 65521).
    let compressed = Data([0x78, 0x9C]) + ZipFixture.deflateRepeating(Data([0]), repeatCount: byteCount)
        + bigEndian(UInt32(byteCount % 65_521) << 16 | 1)
    return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        + pngChunk("IHDR", header) + pngChunk("IDAT", compressed) + pngChunk("IEND", Data())
}

private func encodedGray(width: Int, height: Int, as type: UTType) -> Data {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    )!
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

@Suite("Image distante — plafond de pixels avant décodage", .serialized)
struct RemoteImagePixelLimitTests {
    @Test("PNG entrelacée de 25 millions de pixels : refusée")
    func interlaced() {
        #expect(throws: RemoteImageError.tooManyPixels) {
            try UncachedImageLoader.decode(grayPNG(side: 5_000, interlaced: true), maxPixelSize: 200)
        }
    }

    @Test("GIF de 18 millions de pixels : refusé")
    func otherFormat() {
        let gif = encodedGray(width: 4_200, height: 4_200, as: .gif)
        #expect(throws: RemoteImageError.tooManyPixels) { try UncachedImageLoader.decode(gif, maxPixelSize: 200) }
    }

    @Test("GIF ordinaire : affiché")
    func ordinaryGIF() throws {
        let gif = encodedGray(width: 800, height: 600, as: .gif)
        #expect(try UncachedImageLoader.decode(gif, maxPixelSize: 200).width == 200)
    }

    @Test("Au-delà de 100 millions de pixels : refusée même non entrelacée")
    func huge() {
        #expect(throws: RemoteImageError.tooManyPixels) {
            try UncachedImageLoader.decode(grayPNG(side: 10_100, interlaced: false), maxPixelSize: 200)
        }
    }

    @Test("PNG ordinaire de 25 Mpx et entrelacée de 9 Mpx : affichées")
    func accepted() throws {
        for data in [grayPNG(side: 5_000, interlaced: false), grayPNG(side: 3_000, interlaced: true)] {
            #expect(try UncachedImageLoader.decode(data, maxPixelSize: 200).width == 200)
        }
    }

    @Test("Photo JPEG de 48 millions de pixels : affichée")
    func largePhoto() throws {
        let jpeg = encodedGray(width: 8_064, height: 6_048, as: .jpeg)
        #expect(try UncachedImageLoader.decode(jpeg, maxPixelSize: 200).width == 200)
    }
}
