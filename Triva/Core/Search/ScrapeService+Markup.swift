//
//  ScrapeService+Markup.swift
//  Triva
//
//  Repérage du balisage d'une page en temps LINÉAIRE. Une page est une entrée hostile : avec
//  `<nom…>.*?</nom>`, chaque ouvrante sans fermante faisait parcourir toute la suite (temps quadratique, des heures
//  à 2 Mo, sans arrêt possible). ICU trouve toujours les ouvrantes et les fermantes (mêmes blancs, même casse) ;
//  leur appariement se fait ici, sans jamais relire deux fois la même zone. Résultat identique aux anciens motifs
//  (`ScrapeServiceMarkupTests` les garde comme référence). Positions en UTF-16, jamais en `Character`.
//

import Foundation

nonisolated extension ScrapeService {
    /// Éléments « ouvrante … fermante » d'une même famille, traités en une seule passe.
    struct ElementPattern: Sendable {
        /// `<nom` suivi d'un des caractères attendus, un groupe de capture par nom.
        let opening: NSRegularExpression
        /// `</nom >` de chaque nom, dans le même ordre.
        let closings: [NSRegularExpression]

        /// `try!` : motifs constants, exercés par les tests.
        init(_ names: [String], followedBy lookahead: String) {
            let groups = names.map { "(\($0))" }.joined(separator: "|")
            opening = try! NSRegularExpression(pattern: "<(?:\(groups))(?=\(lookahead))", options: .caseInsensitive)
            closings = names.map { try! NSRegularExpression(pattern: "</\($0)\\s*>", options: .caseInsensitive) }
        }
    }

    struct ElementMatch: Equatable, Sendable {
        let whole: NSRange
        /// Entre le nom et le « > » de l'ouvrante.
        let attributes: NSRange
        let inner: NSRange
    }

    static let titleElement = ElementPattern(["title"], followedBy: "[\\s>]")
    static let linkElement = ElementPattern(["a"], followedBy: "[\\s>]")
    static let rawTextElements = ElementPattern(["script", "style", "noscript", "template"], followedBy: "[\\s/>]")
    static let nonContentElements = ElementPattern(
        ["head", "svg", "nav", "footer", "aside", "select", "textarea"], followedBy: "[\\s/>]"
    )
    static let headerElement = ElementPattern(["header"], followedBy: "[\\s/>]")

    /// Mêmes correspondances que `<(noms)(?=…)[^>]*>(.*?)</\1\s*>`, de gauche à droite et sans chevauchement.
    static func elements(_ pattern: ElementPattern, in html: String, firstOnly: Bool = false) -> [ElementMatch] {
        let nsHTML = html as NSString
        var found: [ElementMatch] = []
        var cursor = 0
        /// Premier « > » connu : ne recule jamais, les ouvrantes arrivant dans l'ordre.
        var tagEnd = -1
        /// Noms dont aucune fermante ne reste : inutile de la rechercher à chaque ouvrante suivante.
        var unclosed: Set<Int> = []
        pattern.opening.enumerateMatches(in: html, range: NSRange(location: 0, length: nsHTML.length)) { match, _, stop in
            guard let match, match.range.location >= cursor,
                  let name = pattern.closings.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }),
                  !unclosed.contains(name) else { return }
            let nameEnd = NSMaxRange(match.range)
            if tagEnd < nameEnd {
                let next = nsHTML.range(of: ">", options: .literal, range: NSRange(location: nameEnd, length: nsHTML.length - nameEnd))
                guard next.location != NSNotFound else {
                    stop.pointee = true
                    return
                }
                tagEnd = next.location
            }
            let contentStart = tagEnd + 1
            let rest = NSRange(location: contentStart, length: nsHTML.length - contentStart)
            guard let closing = pattern.closings[name].firstMatch(in: html, range: rest) else {
                unclosed.insert(name)
                return
            }
            cursor = NSMaxRange(closing.range)
            found.append(ElementMatch(
                whole: NSRange(location: match.range.location, length: cursor - match.range.location),
                attributes: NSRange(location: nameEnd, length: tagEnd - nameEnd),
                inner: NSRange(location: contentStart, length: closing.range.location - contentStart)
            ))
            if firstOnly { stop.pointee = true }
        }
        return found
    }

    /// Commentaires `<!--…-->` : après la dernière fermante, aucune ouvrante n'en a.
    static func removingComments(_ html: String) -> String {
        replacing(commentRegex, in: html, upToLast: "-->")
    }

    /// Remplace jusqu'à la dernière occurrence de `terminator` seulement : aucune correspondance d'un motif qui finit
    /// par lui ne peut exister au-delà, et chaque « < » y ferait parcourir toute la suite pour rien.
    static func replacing(
        _ regex: NSRegularExpression, in text: String, upToLast terminator: String, with template: String = ""
    ) -> String {
        let nsText = text as NSString
        let last = nsText.range(of: terminator, options: [.literal, .backwards])
        guard last.location != NSNotFound else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: NSMaxRange(last)), withTemplate: template)
    }

    private static let commentRegex = try! NSRegularExpression(pattern: "<!--.*?-->", options: .dotMatchesLineSeparators)

    /// `text` sans les zones `ranges` (ordonnées, disjointes).
    static func removing(_ ranges: [NSRange], from text: String) -> String {
        guard !ranges.isEmpty else { return text }
        let nsText = text as NSString
        var result = ""
        var cursor = 0
        for range in ranges {
            result += nsText.substring(with: NSRange(location: cursor, length: range.location - cursor))
            cursor = NSMaxRange(range)
        }
        return result + nsText.substring(from: cursor)
    }
}
