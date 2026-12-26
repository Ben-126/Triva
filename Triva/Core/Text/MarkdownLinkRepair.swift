//
//  MarkdownLinkRepair.swift
//  Triva
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation

/// Recolle un lien Markdown écrit avec une espace en trop : `[texte] (https://…)` devient `[texte](https://…)`.
///
/// Vu sur l'iPhone de Ben (26/12/2026) avec Apple Intelligence : ce n'est alors plus un lien, et les crochets
/// restent affichés. Seules les adresses web sont recollées. Le lien obtenu suit les mêmes règles que les autres
/// (`ExternalLinkDecision`) : hors sources, il demande toujours confirmation avec l'adresse complète.
///
/// Laissés tels quels : le code (un exemple de syntaxe doit rester exact), un crochet échappé, un repère de
/// source `[1]` et la sentinelle de citation de `CitationPresentation`.
nonisolated enum MarkdownLinkRepair {
    private static let gap = "] ("
    private static let webSchemes = ["https://", "http://"]

    static func repaired(_ text: String) -> String {
        guard text.contains(gap) else { return text }
        var result = ""
        var rest = Substring(text)
        var isInCode = false
        while let match = rest.range(of: gap) {
            let head = rest[..<match.lowerBound]
            // Un nombre impair d'accents graves avant le lien : on est dans du code.
            if !head.count(where: { $0 == "`" }).isMultiple(of: 2) { isInCode.toggle() }
            let isLink = !isInCode && endsWithLinkLabel(head) && startsWithWebAddress(rest[match.upperBound...])
            result += head
            result += isLink ? "](" : gap
            rest = rest[match.upperBound...]
        }
        return result + rest
    }

    /// `… [libellé` : libellé non vide, sur une ligne, sans crochet, ni numéro de source ni sentinelle.
    private static func endsWithLinkLabel(_ head: Substring) -> Bool {
        guard let open = head.lastIndex(where: { $0 == "[" || $0 == "]" || $0.isNewline }), head[open] == "[" else {
            return false
        }
        let label = head[head.index(after: open)...]
        guard label.contains(where: { !$0.isWhitespace }), !label.allSatisfy(\.isNumber),
              !label.contains("\u{E000}") else { return false }
        return open == head.startIndex || head[head.index(before: open)] != "\\"
    }

    /// `https://…)` : adresse web fermée par une parenthèse, sans blanc.
    private static func startsWithWebAddress(_ tail: Substring) -> Bool {
        guard let end = tail.firstIndex(where: { $0 == ")" || $0.isWhitespace }), tail[end] == ")" else { return false }
        let address = tail[..<end].lowercased()
        return webSchemes.contains { address.hasPrefix($0) && address.count > $0.count }
    }
}
