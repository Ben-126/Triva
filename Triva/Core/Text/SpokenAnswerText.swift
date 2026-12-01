//
//  SpokenAnswerText.swift
//  Triva
//
//  Chantier 2.7 (mission B) : le texte d'une réponse tel qu'il est LU À VOIX HAUTE, un énoncé par paragraphe (une
//  pause et une reprise propres entre deux). On part du TL;DR et du corps seulement : le raisonnement `<think>` et la
//  liste des sources n'en font jamais partie, et aucune mention « IA » n'est dite (décision de Ben, 2026-11-26).
//  Chaque paragraphe passe par `AnswerPlainText.plain(from:)` (marques [n], Markdown, liens), après quoi :
//  adresse nue -> « lien » ; tableau -> cellules séparées par des virgules, une ligne par phrase ; bloc de code ->
//  « (bloc de code) ». Pas de plafond de longueur : ce n'est pas l'extrait de Siri. Logique pure.
//

import Foundation

nonisolated enum SpokenAnswerText {
    /// Ce que dit la voix à la place d'un bloc de code.
    static let codeBlockPlaceholder = "(bloc de code)"
    /// Ce que dit la voix à la place d'une adresse.
    static let linkPlaceholder = "lien"

    private static let fenceMarkers = ["```", "~~~"]
    /// Ponctuation qui suit une adresse sans en faire partie.
    private static let trailingPunctuation: Set<Character> = [".", ",", ";", ":", "!", "?"]

    /// Les énoncés à lire, dans l'ordre : TL;DR d'abord, puis le corps. Aucun énoncé vide.
    static func utterances(tldr: String?, body: String) -> [String] {
        [tldr ?? "", body].flatMap { utterances(in: $0) }
    }

    // MARK: - Découpage

    private enum Block {
        case text(String)
        case code
    }

    private static func utterances(in text: String) -> [String] {
        blocks(in: text).compactMap { block in
            switch block {
            case .code: codeBlockPlaceholder
            case .text(let paragraph): spoken(paragraph: paragraph)
            }
        }
    }

    /// Paragraphes de texte (séparés par une ligne vide) et blocs de code, dans l'ordre. Un bloc jamais refermé
    /// avale la fin du texte.
    private static func blocks(in text: String) -> [Block] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var blocks: [Block] = []
        var paragraph: [String] = []
        var insideCode = false

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.text(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }

        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if insideCode {
                if isFence(trimmed) { insideCode = false }
            } else if isFence(trimmed) {
                flushParagraph()
                blocks.append(.code)
                insideCode = !isSingleLineFence(trimmed)
            } else if trimmed.isEmpty {
                flushParagraph()
            } else {
                paragraph.append(line)
            }
        }
        flushParagraph()
        return blocks
    }

    private static func isFence(_ trimmedLine: String) -> Bool {
        fenceMarkers.contains { trimmedLine.hasPrefix($0) }
    }

    /// « ```code``` » sur une seule ligne : le bloc s'ouvre et se referme aussitôt.
    private static func isSingleLineFence(_ trimmedLine: String) -> Bool {
        guard let marker = fenceMarkers.first(where: { trimmedLine.hasPrefix($0) }) else { return false }
        return trimmedLine.count > marker.count * 2 && trimmedLine.hasSuffix(marker)
    }

    // MARK: - Un paragraphe

    /// Le paragraphe lisible, ou `nil` s'il ne reste rien à dire (filet, marque seule, ponctuation seule).
    private static func spoken(paragraph: String) -> String? {
        let plain = AnswerPlainText.plain(from: tableRowsFlattened(in: paragraph))
        let text = replacingAddresses(in: plain)
        return text.contains(where: { $0.isLetter || $0.isNumber }) ? text : nil
    }

    // MARK: - Tableaux

    /// Un tableau Markdown devient une ligne par rangée (cellules séparées par des virgules), sans les barres ni le
    /// filet `|---|---|`. Un paragraphe qui n'est pas un tableau n'est pas touché.
    private static func tableRowsFlattened(in paragraph: String) -> String {
        let lines = paragraph.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let hasSeparator = lines.contains(where: isTableSeparator)
        return lines.compactMap { line -> String? in
            if isTableSeparator(line) { return nil }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("|") || (hasSeparator && trimmed.contains("|")) else { return line }
            return cells(of: trimmed).joined(separator: ", ")
        }.joined(separator: "\n")
    }

    /// `|---|:--:|` : une ligne qui n'a que des barres, tirets, deux-points et espaces, avec au moins une barre et un tiret.
    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|"), trimmed.contains("-") else { return false }
        return trimmed.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(of row: String) -> [String] {
        row.split(separator: "|", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // MARK: - Adresses

    /// `https://…` (avec ou sans chevrons) devient « lien » ; la ponctuation qui suit l'adresse reste.
    private static func replacingAddresses(in text: String) -> String {
        guard text.contains("http") else { return text }
        let pattern = /<?https?:\/\/[^\s<>)\]]+>?/
        return text.replacing(pattern) { match in
            let matched = String(match.output)
            let punctuation = matched.reversed().prefix(while: { trailingPunctuation.contains($0) })
            return linkPlaceholder + String(punctuation.reversed())
        }
    }
}
