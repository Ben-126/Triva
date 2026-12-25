//
//  ScrapeServiceMarkupTests.swift
//  TrivaTests
//
//  Le repérage linéaire du balisage doit rendre EXACTEMENT ce que rendaient les anciennes expressions régulières,
//  gardées ici comme référence (elles sont quadratiques : à ne lancer que sur des textes courts).
//

import Foundation
import Testing
@testable import Triva

private nonisolated enum Reference {
    static func regex(_ pattern: String, _ options: NSRegularExpression.Options = [.dotMatchesLineSeparators, .caseInsensitive]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    nonisolated(unsafe) static let title = regex("<title(?=[\\s>])[^>]*>(.*?)</title\\s*>")
    nonisolated(unsafe) static let dataAttribute = regex(
        "\\sdata-[\\w.:-]+\\s*=\\s*(?:\"[^\"]*[<>][^\"]*\"|'[^']*[<>][^']*')", [.caseInsensitive]
    )
    nonisolated(unsafe) static let comment = regex("<!--.*?-->", [.dotMatchesLineSeparators])
    nonisolated(unsafe) static let rawText = regex("<(script|style|noscript|template)(?=[\\s/>])[^>]*>.*?</\\1\\s*>")
    nonisolated(unsafe) static let nonContent = regex("<(head|svg|nav|footer|aside|select|textarea)(?=[\\s/>])[^>]*>.*?</\\1\\s*>")
    nonisolated(unsafe) static let form = regex("</?form(?=[\\s/>])[^>]*>|<input(?=[\\s/>])[^>]*>", [.caseInsensitive])
    nonisolated(unsafe) static let header = regex("<header(?=[\\s/>])[^>]*>.*?</header\\s*>")
    nonisolated(unsafe) static let container = regex("<(/?)(?:article|main)(?=[\\s/>])[^>]*>", [.caseInsensitive])
    nonisolated(unsafe) static let link = regex("<a(?=[\\s>])([^>]*)>(.*?)</a\\s*>")
    nonisolated(unsafe) static let tag = regex("<[^>]+>", [])
    nonisolated(unsafe) static let whitespace = regex("\\s+", [])

    static func matches(_ regex: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    static func removing(_ regex: NSRegularExpression, from text: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "")
    }

    static func stripNonContentTags(_ html: String) -> String {
        let cleaned = [dataAttribute, comment, rawText, nonContent, form].reduce(html) { removing($1, from: $0) }
        let nsHTML = cleaned as NSString
        let containers = matches(container, in: cleaned)
        var result = ""
        var cursor = 0
        var tagIndex = 0
        var depth = 0
        for found in matches(header, in: cleaned) {
            while tagIndex < containers.count, containers[tagIndex].range.location < found.range.location {
                depth = max(0, depth + (containers[tagIndex].range(at: 1).length > 0 ? -1 : 1))
                tagIndex += 1
            }
            guard depth == 0 else { continue }
            result += nsHTML.substring(with: NSRange(location: cursor, length: found.range.location - cursor))
            cursor = NSMaxRange(found.range)
        }
        return result + nsHTML.substring(from: cursor)
    }

    static func visibleText(_ html: String) -> String {
        let spaced = tag.stringByReplacingMatches(
            in: html, range: NSRange(location: 0, length: (html as NSString).length), withTemplate: " "
        )
        let decoded = ScrapeService.decodeHTMLEntities(spaced)
        return whitespace.stringByReplacingMatches(
            in: decoded, range: NSRange(location: 0, length: (decoded as NSString).length), withTemplate: " "
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// SplitMix64 : entrées identiques d'un lancement à l'autre.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

private let names = [
    "script", "SCRIPT", "Style", "noscript", "template", "head", "header", "HEADER", "svg", "nav", "Footer", "aside",
    "select", "textarea", "title", "TITLE", "a", "A", "article", "main", "form", "input", "p", "ſcript", "headers",
]

private let pieces = [
    "<", ">", "/", " ", "\n", "\r\n", "\t", "\u{A0}", "\u{2028}", "\u{B}", "\u{301}", "é", "x", "texte, long.", "=", "\"", "'",
    "!", "--", "<!--", "-->", "<!-->", "<>", " data-x=", " data-y = ", " href=", "#", "&amp;", " class=",
]

private func randomHTML(_ generator: inout SeededGenerator) -> String {
    // Peu de noms par texte : ouvrantes et fermantes s'apparient souvent.
    let chosen = (0..<Int.random(in: 1...3, using: &generator)).map { _ in names.randomElement(using: &generator)! }
    return (0..<Int.random(in: 1...30, using: &generator)).map { _ in
        let name = chosen.randomElement(using: &generator)!
        switch Int.random(in: 0..<12, using: &generator) {
        case 0: return "<" + name
        case 1: return "</" + name
        case 2: return "<" + name + ">"
        case 3: return "</" + name + ">"
        case 4: return "</" + name + " >"
        default: return pieces.randomElement(using: &generator)!
        }
    }.joined()
}

@Suite("Balisage — même résultat que les anciennes expressions régulières")
struct ScrapeServiceMarkupTests {
    private static let caseCount = 20_000

    @Test("Éléments : mêmes zones, attributs et contenu")
    func elements() {
        var generator = SeededGenerator(state: 1)
        let pairs: [(String, ScrapeService.ElementPattern, NSRegularExpression)] = [
            ("title", ScrapeService.titleElement, Reference.title), ("link", ScrapeService.linkElement, Reference.link),
            ("rawText", ScrapeService.rawTextElements, Reference.rawText),
            ("nonContent", ScrapeService.nonContentElements, Reference.nonContent),
            ("header", ScrapeService.headerElement, Reference.header),
        ]
        var found = 0
        for _ in 0..<Self.caseCount {
            let html = randomHTML(&generator)
            for (label, pattern, regex) in pairs {
                let expected = Reference.matches(regex, in: html)
                let actual = ScrapeService.elements(pattern, in: html)
                found += actual.count
                guard actual.map(\.whole) == expected.map(\.range) else {
                    Issue.record("\(label) : \(html.debugDescription)")
                    return
                }
                if label == "title" { #expect(actual.map(\.inner) == expected.map { $0.range(at: 1) }) }
                if label == "link" {
                    #expect(actual.map(\.attributes) == expected.map { $0.range(at: 1) })
                    #expect(actual.map(\.inner) == expected.map { $0.range(at: 2) })
                }
            }
        }
        #expect(found > Self.caseCount / 10, "le générateur doit produire de vraies correspondances")
    }

    @Test("Nettoyage complet et texte visible identiques")
    func pipeline() {
        var generator = SeededGenerator(state: 2)
        var changed = 0
        for _ in 0..<Self.caseCount {
            let html = randomHTML(&generator)
            let expected = Reference.stripNonContentTags(html)
            if expected != html { changed += 1 }
            let actual = ScrapeService.stripNonContentTags(html)
            guard actual.utf8.elementsEqual(expected.utf8),
                  ScrapeService.visibleText(of: html).utf8.elementsEqual(Reference.visibleText(html).utf8) else {
                Issue.record("\(html.debugDescription)")
                return
            }
        }
        #expect(changed > Self.caseCount / 10, "le générateur doit produire du non-contenu")
    }
}
