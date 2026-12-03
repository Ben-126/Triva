//
//  FeedBodyImage.swift
//  Triva
//
//  Created by ben podrojsky on 03/12/2026.
//

import Foundation

/// Lit la première image du corps HTML d'un article de flux (`<img>` dans `content:encoded`).
///
/// ## Pourquoi
/// Numerama et Frandroid ont cessé de déclarer leurs images par `media:*` : relevé du 2026-12-03,
/// 15 articles sur 15 n'ont plus qu'un `<img>` dans le corps. Sans cette lecture, leurs vignettes
/// ne s'affichent plus. Les deux éditeurs écrivent que leurs flux « peuvent être reproduits
/// librement » : l'image du flux en fait partie.
///
/// ## Règles
/// - Réservé aux sources qui l'autorisent (`FeedSource.usesBodyImage`) : jamais un repli global.
///   Les conditions de Penske Media (§ 14) interdisent par exemple d'afficher leurs images
///   hébergées ailleurs que sur leurs sites : Billboard et les autres sources PMC n'ont pas
///   l'indicateur.
/// - https seulement, jamais de remontée de `http` vers `https` : une image qui n'est pas servie
///   en https n'est pas affichée.
/// - Un pixel de suivi (1×1 ou 2×2 au plus, quand ses dimensions sont déclarées) est sauté.
/// - Seul le début du corps est lu (`maximumBodyLength`) : un corps peut faire 800 Ko.
nonisolated enum FeedBodyImage {
    /// Nombre de caractères du corps analysés. La première image est presque toujours en tête.
    static let maximumBodyLength = 65_536
    /// Côté maximal (en pixels déclarés) d'une image prise pour un pixel de suivi.
    static let trackingPixelMaximumSide = 2

    /// Adresse brute (telle qu'écrite dans le HTML) de la première image utilisable, ou `nil`.
    static func firstSource(in html: String) -> String? {
        var rest = html.prefix(maximumBodyLength)[...]
        while let open = rest.range(of: "<img", options: .caseInsensitive) {
            guard let close = rest[open.upperBound...].firstIndex(of: ">") else { return nil }
            let tag = rest[open.upperBound..<close]
            rest = rest[rest.index(after: close)...]
            // « <imgx » n'est pas une image : après le nom, une espace ou « / » est attendu.
            guard let next = tag.first, next.isWhitespace || next == "/" else { continue }
            if let source = usableSource(in: attributes(of: tag)) { return source }
        }
        return nil
    }

    /// Adresse https absolue de `raw`, résolue avec `base` (l'adresse de l'article) quand elle est
    /// relative ; `nil` si elle est vide, si elle n'est pas en https, ou si elle est relative sans
    /// base https pour la résoudre.
    static func resolved(_ raw: String, relativeTo base: String) -> String? {
        let text = FeedText.plain(raw)
        guard !text.isEmpty else { return nil }
        let candidate = text.hasPrefix("//") ? "https:" + text : text
        let url: URL?
        if let absolute = URL(string: candidate), absolute.scheme != nil {
            url = absolute
        } else {
            url = URL(string: candidate, relativeTo: URL(string: base))?.absoluteURL
        }
        guard let url, url.scheme?.lowercased() == "https", url.host()?.isEmpty == false else { return nil }
        return url.absoluteString
    }

    // MARK: Balise `<img>`

    private static func usableSource(in attributes: [String: String]) -> String? {
        if let width = declaredSide(attributes["width"]), width <= trackingPixelMaximumSide { return nil }
        if let height = declaredSide(attributes["height"]), height <= trackingPixelMaximumSide { return nil }
        for name in ["src", "data-src"] {
            guard let value = attributes[name]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty, !value.lowercased().hasPrefix("data:") else { continue }
            return value
        }
        return nil
    }

    /// « 1 », « 1px » : les chiffres du début. Un pourcentage ou une valeur illisible : `nil`
    /// (impossible à comparer à un pixel).
    private static func declaredSide(_ value: String?) -> Int? {
        guard let value = value?.trimmingCharacters(in: .whitespaces) else { return nil }
        let digits = value.prefix { $0.isNumber }
        let suffix = value.dropFirst(digits.count).lowercased()
        guard !digits.isEmpty, suffix.isEmpty || suffix == "px" else { return nil }
        return Int(digits)
    }

    /// Attributs d'une balise (noms en minuscules, premier gagnant), valeurs entre guillemets
    /// simples, doubles ou sans guillemets.
    private static func attributes(of tag: Substring) -> [String: String] {
        var result: [String: String] = [:]
        var index = tag.startIndex
        let end = tag.endIndex
        func skip(while predicate: (Character) -> Bool) {
            while index < end, predicate(tag[index]) { index = tag.index(after: index) }
        }
        while index < end {
            skip { $0.isWhitespace || $0 == "/" }
            let nameStart = index
            skip { !$0.isWhitespace && $0 != "=" && $0 != "/" }
            let name = tag[nameStart..<index].lowercased()
            skip { $0.isWhitespace }
            guard index < end, tag[index] == "=" else {
                if !name.isEmpty, result[name] == nil { result[name] = "" }
                if index < end, nameStart == index { index = tag.index(after: index) }
                continue
            }
            index = tag.index(after: index)
            skip { $0.isWhitespace }
            let value = readValue(in: tag, from: &index)
            if !name.isEmpty, result[name] == nil { result[name] = value }
        }
        return result
    }

    private static func readValue(in tag: Substring, from index: inout Substring.Index) -> String {
        guard index < tag.endIndex else { return "" }
        let first = tag[index]
        if first == "\"" || first == "'" {
            let start = tag.index(after: index)
            let close = tag[start...].firstIndex(of: first) ?? tag.endIndex
            index = close < tag.endIndex ? tag.index(after: close) : close
            return String(tag[start..<close])
        }
        let start = index
        while index < tag.endIndex, !tag[index].isWhitespace { index = tag.index(after: index) }
        return String(tag[start..<index])
    }
}
