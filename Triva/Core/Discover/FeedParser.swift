//
//  FeedParser.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import Foundation

/// Flux illisible : ni RSS ni Atom, ou XML trop abîmé pour en tirer un seul article.
nonisolated enum FeedParseError: Error, Sendable, Equatable {
    case unreadable
}

/// Lecteur `XMLParser` de flux RSS 2.0 et Atom, sans dépendance (même méthode que
/// `ArXivAtomParser`).
///
/// - `shouldProcessNamespaces` reste à `false` : les éléments arrivent avec leur préfixe
///   (`media:content`, `dc:date`, `content:encoded`), ce qui évite de dépendre du préfixe
///   choisi par chaque éditeur dans sa déclaration `xmlns`... et d'un nom qualifié ambigu.
/// - Pas d'entités externes (`shouldResolveExternalEntities == false`) : pas de vecteur
///   XXE sur une réponse réseau.
/// - Le texte n'est accumulé que pour les éléments utiles. Le corps des articles
///   (`content`, `content:encoded`) n'est JAMAIS gardé (voir `FeedItem`), ce qui évite aussi
///   de copier 800 Ko de HTML pour rien. Seule exception, pour les sources qui l'autorisent
///   (`bodyImage`) : le début du corps est lu pour y trouver la première image (`FeedBodyImage`),
///   puis jeté.
/// - Un flux coupé en cours de route rend les articles déjà lus plutôt que rien.
nonisolated final class FeedParser: NSObject, XMLParserDelegate {
    private var items: [FeedItem] = []
    private var current: PartialItem?
    private var captured: String?
    private var buffer = ""
    /// Vrai entre `<author>` et `</author>` : seul `<name>` y est un nom d'auteur (Atom).
    private var insideAuthor = false
    /// Lire la première image du corps (`FeedSource.usesBodyImage`).
    private let bodyImage: Bool
    /// Longueur maximale de l'extrait (`FeedSource.summaryLimit`).
    private let summaryLimit: Int?

    private init(bodyImage: Bool, summaryLimit: Int?) {
        self.bodyImage = bodyImage
        self.summaryLimit = summaryLimit
        super.init()
    }

    /// Image candidate par ordre de préférence : `media:content` > `media:thumbnail` >
    /// `enclosure`. Variety envoie plusieurs `media:content` par article : on garde le premier.
    private struct PartialItem {
        var title = ""
        var link = ""
        var summary = ""
        var published = ""
        var updated = ""
        var mediaContent: String?
        var mediaThumbnail: String?
        var enclosure: String?
        /// Adresse brute de la première image du corps HTML, résolue en fin d'article avec son lien.
        var bodyImage: String?
        /// Auteurs dans l'ordre du flux (`dc:creator`, Atom `<author><name>`, RSS `author`) ; doublons retirés à la fin.
        var creators: [String] = []
        var atomNames: [String] = []
        var rssAuthors: [String] = []
    }

    /// Éléments dont on garde le texte, dans un article.
    private static let capturedElements: Set<String> = [
        "title", "link", "description", "summary", "pubDate", "published", "updated", "dc:date",
        "dc:creator", "author", "name",
    ]

    /// - Parameters:
    ///   - bodyImage: lire la première image du corps à défaut d'image déclarée (`FeedSource.usesBodyImage`).
    ///   - summaryLimit: nombre maximal de caractères de l'extrait (`FeedSource.summaryLimit`).
    /// Éléments qui portent le corps HTML : lus seulement avec `bodyImage`.
    private static let bodyElements: Set<String> = ["content:encoded", "content"]

    static func items(
        from data: Data, bodyImage: Bool = false, summaryLimit: Int? = nil
    ) throws(FeedParseError) -> [FeedItem] {
        // Avant l'analyse : `XMLParser` n'a ni délai ni annulation (voir `XMLAttributeGuard`).
        var attributeGuard = XMLAttributeGuard.feed
        guard attributeGuard.accepts(data) else { throw .unreadable }
        let delegate = FeedParser(bodyImage: bodyImage, summaryLimit: summaryLimit)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.shouldProcessNamespaces = false
        parser.delegate = delegate
        let completed = parser.parse()
        if !completed && delegate.items.isEmpty { throw .unreadable }
        return delegate.items
    }

    // MARK: XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        if elementName == "item" || elementName == "entry" {
            current = PartialItem()
            return
        }
        guard current != nil else { return }
        buffer = ""
        if elementName == "author" { insideAuthor = true }
        // `name` n'est un auteur qu'à l'intérieur de `<author>` ; ailleurs on l'ignore.
        let wanted = (Self.capturedElements.contains(elementName) && (elementName != "name" || insideAuthor))
            || (bodyImage && Self.bodyElements.contains(elementName))
        captured = wanted ? elementName : nil
        switch elementName {
        case "link": readAtomLink(attributeDict)
        case "media:content": readMediaContent(attributeDict)
        case "media:thumbnail": readMediaThumbnail(attributeDict)
        case "enclosure": readEnclosure(attributeDict)
        default: break
        }
    }

    /// Arrêt à la première erreur : sinon l'analyseur continue de découper la suite (sans plus rien rendre), et
    /// `XMLAttributeGuard`, qui suppose un XML bien formé, ne voit plus les mêmes balises que lui (mesuré).
    func parser(_ parser: XMLParser, parseErrorOccurred parseError: any Error) {
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        append(string)
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        append(String(decoding: CDATABlock, as: UTF8.self))
    }

    /// Un corps HTML peut peser 800 Ko : au-delà du début utile, le reste n'est pas copié.
    private func append(_ text: String) {
        guard let captured else { return }
        if Self.bodyElements.contains(captured), buffer.utf8.count >= FeedBodyImage.maximumBodyLength { return }
        buffer += text
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if elementName == "item" || elementName == "entry" {
            if let finished = current, let item = Self.makeItem(finished, summaryLimit: summaryLimit) {
                items.append(item)
            }
            current = nil
            captured = nil
            return
        }
        if elementName == "author" { insideAuthor = false }
        guard current != nil, captured == elementName else { return }
        store(buffer, for: elementName)
        captured = nil
        buffer = ""
    }

    // MARK: Lecture d'un article

    private func store(_ text: String, for element: String) {
        switch element {
        case "content:encoded", "content":
            if current?.bodyImage == nil { current?.bodyImage = FeedBodyImage.firstSource(in: text) }
        case "title": current?.title = text
        case "link": if current?.link.isEmpty ?? false { current?.link = text }
        case "description", "summary": current?.summary = text
        case "pubDate", "published", "dc:date": if current?.published.isEmpty ?? false { current?.published = text }
        case "updated": current?.updated = text
        case "dc:creator": Self.append(FeedText.plain(text), to: &current!.creators)
        case "name": Self.append(FeedText.plain(text), to: &current!.atomNames)
        case "author": Self.append(Self.rssAuthorName(FeedText.plain(text)), to: &current!.rssAuthors)
        default: break
        }
    }

    /// Atom : `<link href="…" rel="alternate"/>`. Les liens `self`, `enclosure`, `replies`…
    /// ne sont pas la page de l'article. En RSS, `<link>` porte l'adresse comme texte :
    /// sans attribut `href`, cette fonction ne fait rien et `store` prend le texte.
    private func readAtomLink(_ attributes: [String: String]) {
        guard let href = attributes["href"] else { return }
        let rel = attributes["rel"] ?? "alternate"
        if rel == "alternate", current?.link.isEmpty ?? false { current?.link = href }
    }

    /// `media:content` n'est une vignette que si c'est une image : `medium="image"` ou un
    /// type `image/*`. Sans l'un ni l'autre, on regarde l'extension (certains éditeurs
    /// n'écrivent que l'adresse). Une vidéo ou un son ne devient jamais une vignette.
    private func readMediaContent(_ attributes: [String: String]) {
        guard current?.mediaContent == nil, let url = attributes["url"] else { return }
        let medium = attributes["medium"]?.lowercased()
        let type = attributes["type"]?.lowercased()
        let isImage = medium == "image"
            || type?.hasPrefix("image/") == true
            || (medium == nil && type == nil && Self.looksLikeImage(url))
        if isImage { current?.mediaContent = url }
    }

    private func readMediaThumbnail(_ attributes: [String: String]) {
        if current?.mediaThumbnail == nil { current?.mediaThumbnail = attributes["url"] }
    }

    private func readEnclosure(_ attributes: [String: String]) {
        guard current?.enclosure == nil, let url = attributes["url"] else { return }
        let type = attributes["type"]?.lowercased()
        if type?.hasPrefix("image/") == true || (type == nil && Self.looksLikeImage(url)) {
            current?.enclosure = url
        }
    }

    private static func looksLikeImage(_ url: String) -> Bool {
        let path = (URL(string: url)?.path() ?? url).lowercased()
        return [".jpg", ".jpeg", ".png", ".webp", ".gif", ".avif"].contains { path.hasSuffix($0) }
    }

    private static func append(_ name: String, to names: inout [String]) {
        guard !name.isEmpty else { return }
        names.append(name)
    }

    /// RSS 2.0 écrit `<author>` comme une adresse e-mail, parfois suivie du nom entre parenthèses :
    /// « jean@exemple.fr (Jean Dupont) ». On ne garde que le nom, jamais une adresse e-mail.
    static func rssAuthorName(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close {
            return String(text[text.index(after: open)..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.contains("@") ? "" : text
    }

    /// `dc:creator` d'abord (le plus fiable), puis Atom `<author><name>`, puis RSS `<author>`.
    private static func author(of partial: PartialItem) -> String? {
        guard let names = [partial.creators, partial.atomNames, partial.rssAuthors].first(where: { !$0.isEmpty }) else {
            return nil
        }
        // Une seule passe : chercher chaque nom dans la liste coûtait 86 s pour 60 000 auteurs (mesuré, Debug).
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }.joined(separator: ", ")
    }

    /// Un article sans titre ou sans adresse n'est pas affichable : il est écarté ici.
    private static func makeItem(_ partial: PartialItem, summaryLimit: Int?) -> FeedItem? {
        let title = FeedText.plain(partial.title)
        let link = partial.link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !link.isEmpty else { return nil }
        let dateText = partial.published.isEmpty ? partial.updated : partial.published
        return FeedItem(
            title: title,
            link: link,
            summary: FeedText.plainOrNil(partial.summary, maximumLength: summaryLimit),
            imageURL: partial.mediaContent ?? partial.mediaThumbnail ?? partial.enclosure
                ?? partial.bodyImage.flatMap { FeedBodyImage.resolved($0, relativeTo: link) },
            publishedAt: FeedDate.parse(dateText),
            author: author(of: partial)
        )
    }
}
