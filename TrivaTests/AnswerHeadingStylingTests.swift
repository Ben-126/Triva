//
//  AnswerHeadingStylingTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 09/12/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Triva

/// Titres Markdown d'une réponse (`CitationPresentation.applyingHeadings`) :
/// « ## Données générales » s'affichait avec ses `##` (vu sur iPhone le
/// 09/12), l'analyse `.inlineOnlyPreservingWhitespace` n'interprétant pas
/// les titres. Suite NON isolée : tout ce qu'elle teste est `nonisolated`.
@Suite("Réponse — titres Markdown")
struct AnswerHeadingStylingTests {

    private func rendered(_ text: String, sourceCount: Int = 0, isStreaming: Bool = false) -> AttributedString {
        let parsed = CitationParser.parse(text, sourceCount: sourceCount)
        return CitationPresentation.attributedText(for: parsed, isStreaming: isStreaming)
    }

    /// Police du passage qui contient `fragment`, `nil` si aucune.
    private func font(of fragment: String, in text: AttributedString) -> Font? {
        guard let range = text.range(of: fragment) else { return nil }
        return text[range].runs.first?.font
    }

    @Test("Le cas vu sur iPhone : titre suivi directement d'une ligne de texte")
    func headingFollowedByText() {
        let text = rendered("## Données générales\nLa ville compte 2 millions d'habitants.\n\n## Évolution récente\nElle grandit.")
        let characters = String(text.characters)
        #expect(!characters.contains("#"))
        #expect(characters == "Données générales\nLa ville compte 2 millions d'habitants.\n\nÉvolution récente\nElle grandit.")
        #expect(font(of: "Données générales", in: text) == CitationPresentation.headingFont)
        #expect(font(of: "Évolution récente", in: text) == CitationPresentation.headingFont)
        #expect(font(of: "La ville compte", in: text) == nil)
    }

    @Test("Les six niveaux de titre", arguments: 1...6)
    func allLevels(level: Int) {
        let text = rendered(String(repeating: "#", count: level) + " Titre\nCorps.")
        #expect(String(text.characters) == "Titre\nCorps.")
        #expect(font(of: "Titre", in: text) == CitationPresentation.headingFont)
    }

    @Test("Pas un titre", arguments: [
        "#hashtag en tête",
        "####### sept dièses",
        "Le numéro ## 4 au milieu",
        "`## du code`",
        "##",
    ])
    func notAHeading(input: String) {
        let text = rendered(input)
        #expect(String(text.characters).contains("#"))
        #expect(text.runs.allSatisfy { $0.font != CitationPresentation.headingFont })
    }

    @Test("Dièses de fermeture et indentation jusqu'à 3 espaces retirés")
    func closingSequenceAndIndent() {
        #expect(String(rendered("## Titre ##\nCorps.").characters) == "Titre\nCorps.")
        #expect(String(rendered("   ### Titre\nCorps.").characters) == "Titre\nCorps.")
    }

    @Test("Une citation dans un titre garde son badge et sa police")
    func citationInsideHeading() {
        let text = rendered("## Population[1]\nTexte[2].", sourceCount: 2)
        #expect(!String(text.characters).contains("#"))
        let badges = text.runs.compactMap { run in run.link.flatMap(CitationPresentation.citationIndex(from:)) }
        #expect(badges == [1, 2])
        let badgeRun = text.runs.first { $0.link.flatMap(CitationPresentation.citationIndex(from:)) == 1 }
        #expect(badgeRun?.font == CitationPresentation.badgeFont)
        #expect(font(of: "Population", in: text) == CitationPresentation.headingFont)
    }

    @Test("Gras dans un titre : interprété, sans astérisques")
    func boldInsideHeading() {
        let text = rendered("## **Paris** aujourd'hui\nCorps.")
        #expect(String(text.characters) == "Paris aujourd'hui\nCorps.")
        #expect(font(of: "Paris", in: text) == CitationPresentation.headingFont)
    }

    @Test("Pendant le streaming, un titre commencé est déjà un titre")
    func streamingHeading() {
        let text = rendered("Intro.\n\n## Évol", isStreaming: true)
        #expect(String(text.characters) == "Intro.\n\nÉvol")
        #expect(font(of: "Évol", in: text) == CitationPresentation.headingFont)
    }

    @Test("Un commentaire dans un bloc de code clôturé n'est pas un titre")
    func fencedCodeComment() {
        let text = rendered("Installe :\n```\n# installer les dépendances\npip install x\n```\nFin.")
        #expect(String(text.characters).contains("# installer les dépendances"))
        #expect(text.runs.allSatisfy { $0.font != CitationPresentation.headingFont })
    }

    @Test("Pendant le streaming, un marqueur seul en dernière ligne n'est pas affiché", arguments: ["##", "## ", "#"])
    func streamingBareMarkerHidden(marker: String) {
        let text = rendered("Intro.\n\n" + marker, isStreaming: true)
        #expect(!String(text.characters).contains("#"))
    }

    @Test("Hors streaming, un marqueur seul reste tel quel")
    func finishedBareMarkerKept() {
        #expect(String(rendered("Intro.\n\n##").characters).hasSuffix("##"))
    }

    @Test("VoiceOver ne lit pas les dièses")
    func accessibilityTextHasNoHashes() {
        let text = rendered("## Données générales\nTexte[1].", sourceCount: 1)
        let spoken = CitationPresentation.accessibilityText(fromRendered: text)
        #expect(!spoken.contains("#"))
        #expect(spoken.hasPrefix("Données générales\n"))
    }
}
