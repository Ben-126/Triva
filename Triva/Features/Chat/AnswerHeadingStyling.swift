//
//  AnswerHeadingStyling.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation
import SwiftUI

// MARK: - Titres Markdown d'une réponse

extension CitationPresentation {

    /// Police d'un titre de réponse (`## Titre`) : `.headline`, le corps en
    /// semi-gras. Même taille que le texte : un titre plus grand ferait
    /// « document » dans une bulle de conversation, et `.headline` suit
    /// Dynamic Type. Tous les niveaux (1 à 6) partagent ce style : une
    /// réponse n'a pas assez de profondeur pour justifier une échelle.
    nonisolated static let headingFont: Font = .headline

    /// Plus grand niveau de titre ATX (CommonMark) : `######`.
    private nonisolated static let maxHeadingLevel = 6
    /// Indentation tolérée devant un titre (CommonMark : 3 espaces au plus,
    /// 4 en font un bloc de code).
    private nonisolated static let maxHeadingIndent = 3

    /// Rend les titres Markdown d'un texte DÉJÀ analysé en mode « en ligne ».
    ///
    /// ## Pourquoi après coup
    /// `.inlineOnlyPreservingWhitespace` garde les sauts de ligne (une réponse
    /// en a besoin) mais n'interprète aucun bloc : « ## Données générales »
    /// restait affiché avec ses dièses (vu sur iPhone le 09/12, réponse
    /// Apple Intelligence). L'analyse complète (`.full`) interprète les
    /// titres mais aplatit les sauts de ligne et les paragraphes en
    /// attributs de présentation que `Text` n'affiche pas. On garde donc
    /// l'analyse en ligne, et on traite ici la seule syntaxe de bloc qui
    /// s'affichait mal : une ligne qui commence par 1 à 6 `#` suivis d'une
    /// espace (jusqu'à 3 espaces devant) devient son texte, sans les `#`
    /// ni la suite de `#` de fermeture, en `headingFont`.
    ///
    /// Appliqué APRÈS la pose des badges : une citation dans un titre garde
    /// son lien et sa police (`badgeFont`), seuls les passages sans police
    /// reçoivent celle du titre. Un `#` en code (`` `## x` ``) n'est pas un
    /// titre. Les listes « - » et « 1. » restent telles quelles : lisibles
    /// en texte brut, elles ne s'affichent pas mal.
    ///
    /// Limite assumée : un `\##` échappé par le modèle s'affiche aussi en
    /// titre (l'analyse a déjà retiré la barre oblique), cas jamais vu.
    nonisolated static func applyingHeadings(_ text: AttributedString) -> AttributedString {
        let characters = text.characters
        // Chemin rapide : la vue est réévaluée pendant le streaming.
        guard characters.contains("#") else { return text }
        var result = AttributedString()
        var lineStart = characters.startIndex
        var insideFence = false
        while lineStart < characters.endIndex {
            let lineEnd = characters[lineStart...].firstIndex(of: "\n") ?? characters.endIndex
            let line = text[lineStart..<lineEnd]
            if isFence(line) { insideFence.toggle() }
            if !insideFence, let content = headingContentRange(in: line) {
                result.append(styledHeading(text[content]))
            } else {
                result.append(line)
            }
            guard lineEnd < characters.endIndex else { break }
            let next = characters.index(after: lineEnd)
            result.append(text[lineEnd..<next])
            lineStart = next
        }
        return result
    }

    /// Pendant le streaming, le corps affiché est coupé au dernier blanc
    /// (`MessageBubblePresentation.displayedBody`) : « ## Évolution » passe
    /// par « ## » seul, qui n'est pas encore un titre et s'afficherait brut
    /// le temps d'un palier. Une DERNIÈRE ligne faite seulement de 1 à 6 `#`
    /// (et de blancs) est donc retirée tant que la réponse s'écrit.
    nonisolated static func droppingTrailingBareMarker(_ text: AttributedString) -> AttributedString {
        let characters = text.characters
        guard characters.last == "#" || characters.last?.isWhitespace == true else { return text }
        let lineStart = characters.lastIndex(of: "\n").map { characters.index(after: $0) } ?? characters.startIndex
        let lastLine = String(characters[lineStart...]).trimmingCharacters(in: .whitespaces)
        guard !lastLine.isEmpty, lastLine.count <= maxHeadingLevel, lastLine.allSatisfy({ $0 == "#" }) else { return text }
        return AttributedString(text[..<lineStart])
    }

    /// Ligne qui ouvre ou ferme un bloc de code clôturé (```` ``` ```` ou
    /// `~~~`, 3 espaces devant au plus) : aucune ligne du bloc n'est un titre
    /// (« # installer les dépendances » dans un script).
    private nonisolated static func isFence(_ line: AttributedSubstring) -> Bool {
        let raw = String(line.characters)
        let indent = raw.prefix { $0 == " " }.count
        guard indent <= maxHeadingIndent else { return false }
        let trimmed = raw.dropFirst(indent)
        return trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~")
    }

    /// Plage du texte d'un titre, sans marqueur ni fermeture. `nil` si la
    /// ligne n'est pas un titre.
    private nonisolated static func headingContentRange(
        in line: AttributedSubstring
    ) -> Range<AttributedString.Index>? {
        let characters = line.characters
        var cursor = characters.startIndex
        var indent = 0
        while cursor < characters.endIndex, characters[cursor] == " ", indent <= maxHeadingIndent {
            indent += 1
            cursor = characters.index(after: cursor)
        }
        let markerStart = cursor
        var level = 0
        while cursor < characters.endIndex, characters[cursor] == "#" {
            level += 1
            cursor = characters.index(after: cursor)
        }
        guard indent <= maxHeadingIndent, (1...maxHeadingLevel).contains(level),
              cursor < characters.endIndex, characters[cursor] == " " || characters[cursor] == "\t",
              !isCode(line[markerStart..<cursor])
        else { return nil }
        while cursor < characters.endIndex, characters[cursor] == " " || characters[cursor] == "\t" {
            cursor = characters.index(after: cursor)
        }
        let contentEnd = endTrimmingClosingSequence(characters, from: cursor)
        guard cursor < contentEnd else { return nil }
        return cursor..<contentEnd
    }

    /// Fin du texte d'un titre : sans les blancs de fin, ni la suite de `#`
    /// de fermeture quand un blanc la précède (« ## Titre ## »).
    private nonisolated static func endTrimmingClosingSequence(
        _ characters: AttributedString.CharacterView,
        from start: AttributedString.Index
    ) -> AttributedString.Index {
        var end = trimmingTrailingBlanks(characters, from: start, to: characters.endIndex)
        var hashStart = end
        while hashStart > start, characters[characters.index(before: hashStart)] == "#" {
            hashStart = characters.index(before: hashStart)
        }
        if hashStart < end, hashStart > start, characters[characters.index(before: hashStart)] == " " {
            end = trimmingTrailingBlanks(characters, from: start, to: hashStart)
        }
        return end
    }

    private nonisolated static func trimmingTrailingBlanks(
        _ characters: AttributedString.CharacterView,
        from start: AttributedString.Index,
        to end: AttributedString.Index
    ) -> AttributedString.Index {
        var end = end
        while end > start, characters[characters.index(before: end)].isWhitespace {
            end = characters.index(before: end)
        }
        return end
    }

    private nonisolated static func isCode(_ slice: AttributedSubstring) -> Bool {
        slice.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true }
    }

    /// Le texte du titre en `headingFont`, sauf les passages qui ont déjà
    /// une police (badge de citation).
    private nonisolated static func styledHeading(_ slice: AttributedSubstring) -> AttributedString {
        var heading = AttributedString(slice)
        let unstyled = heading.runs.filter { $0.font == nil }.map(\.range)
        for range in unstyled {
            heading[range].font = headingFont
        }
        return heading
    }
}
