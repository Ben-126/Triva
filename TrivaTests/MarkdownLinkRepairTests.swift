//
//  MarkdownLinkRepairTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation
import Testing
@testable import Triva

@Suite("Liens Markdown écrits avec une espace en trop")
struct MarkdownLinkRepairTests {
    @Test("Le lien est recollé", arguments: [
        ("[texte] (https://bit.ly/test).", "[texte](https://bit.ly/test)."),
        ("Voir [le site] (http://example.com/a?b=c) et [l'autre] (https://example.org).",
         "Voir [le site](http://example.com/a?b=c) et [l'autre](https://example.org)."),
        ("[Article 5] (HTTPS://example.com)", "[Article 5](HTTPS://example.com)"),
        ("Le code `a` puis [b] (https://example.com)", "Le code `a` puis [b](https://example.com)"),
    ])
    func repairs(input: String, expected: String) {
        #expect(MarkdownLinkRepair.repaired(input) == expected)
    }

    @Test("Tout autre texte reste identique", arguments: [
        "[texte](https://example.com)",
        "Une note [voir plus] (en anglais).",
        "Une source [1] (https://example.com)",
        "[] (https://example.com)",
        "[a [b]] (https://example.com)",
        "[texte] (https://example.com",
        "[texte] (https://example.com suite)",
        "[texte] (shortcuts://run)",
        "[première\nligne] (https://example.com)",
        "Écris `[texte] (https://example.com)` pour un lien.",
        "```\n[texte] (https://example.com)\n```",
        "\\[texte] (https://example.com)",
        "texte] (https://example.com)",
        "[\u{E000}] (https://example.com)",
        "",
    ])
    func leavesUntouched(text: String) {
        #expect(MarkdownLinkRepair.repaired(text) == text)
    }

    @Test("Réponse affichée : un vrai lien, sans crochets, et la citation reste un badge")
    func rendersAsLink() throws {
        let parsed = CitationParser.parse("[texte] (https://bit.ly/test) [1].", sourceCount: 1)
        let rendered = CitationPresentation.attributedText(for: parsed, isStreaming: false)
        #expect(String(rendered.characters) == "texte [1].")
        let links = rendered.runs.compactMap(\.link)
        #expect(links == [try #require(URL(string: "https://bit.ly/test")), try #require(CitationPresentation.url(forCitationIndex: 1))])
    }

    @Test("Lecture à voix haute et aperçu : l'adresse n'est ni lue ni montrée")
    func plainTexts() {
        #expect(AnswerPlainText.plain(from: "Voir [ce site] (https://example.com).") == "Voir ce site.")
    }
}
