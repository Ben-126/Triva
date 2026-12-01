//
//  SpokenAnswerTextTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : le texte lu à voix haute. Un énoncé par paragraphe, sans marques [n], raisonnement ni
//  sources ; adresses nues, tableaux et blocs de code réécrits. Logique pure.
//

import Foundation
import Testing
@testable import Triva

@Suite("Texte lu à voix haute")
struct SpokenAnswerTextTests {
    @Test("Un énoncé par paragraphe, dans l'ordre")
    func oneUtterancePerParagraph() {
        let body = "Premier paragraphe.\n\nSecond paragraphe.\n\n\n\nTroisième."
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body)
                == ["Premier paragraphe.", "Second paragraphe.", "Troisième."])
    }

    @Test("Le TL;DR est lu en premier, puis le corps")
    func tldrComesFirst() {
        #expect(SpokenAnswerText.utterances(tldr: "En bref : oui.", body: "Détail.")
                == ["En bref : oui.", "Détail."])
    }

    @Test("Un TL;DR vide ou fait de blancs n'ajoute rien")
    func blankTldrIsIgnored() {
        #expect(SpokenAnswerText.utterances(tldr: "  \n ", body: "Corps.") == ["Corps."])
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "Corps.") == ["Corps."])
    }

    @Test("Les marques de source [n] ne sont jamais lues")
    func citationMarksAreRemoved() {
        let result = SpokenAnswerText.utterances(tldr: "Oui[1].", body: "Paris est la capitale[1][2]. Elle est grande [12].")
        #expect(result == ["Oui.", "Paris est la capitale. Elle est grande."])
    }

    @Test("La mise en forme Markdown disparaît dans chaque paragraphe")
    func markdownIsStripped() {
        let body = "## Titre\n\nLe **soleil** est une `étoile`.\n\n- Idée une\n- Idée deux"
        let result = SpokenAnswerText.utterances(tldr: nil, body: body)
        #expect(result == ["Titre", "Le soleil est une étoile.", "Idée une. Idée deux"])
    }

    @Test("Un lien Markdown est lu par son texte seulement")
    func markdownLinkKeepsLabel() {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "Voir [cette page](https://example.com/a) ici.")
                == ["Voir cette page ici."])
    }

    @Test("Une adresse nue devient « lien », la ponctuation de fin reste", arguments: [
        ("Voir https://example.com/a/b pour plus.", "Voir lien pour plus."),
        ("Voir https://example.com/a.", "Voir lien."),
        ("Voir (https://example.com/a), puis la suite.", "Voir (lien), puis la suite."),
        ("Sites : http://a.fr et https://b.org/x?y=1&z=2 !", "Sites : lien et lien !"),
        ("Voir <https://example.com/a>.", "Voir lien.")
    ])
    func bareAddressBecomesLink(input: String, expected: String) {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: input) == [expected])
    }

    @Test("Un lien Markdown dont le texte est une adresse est lu « lien »")
    func markdownLinkWithAddressLabel() {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "[https://example.com](https://example.com)")
                == ["lien"])
    }

    @Test("Un tableau est lu ligne par ligne, sans les barres ni le filet de séparation")
    func tableIsReadRowByRow() {
        let table = """
        | Pays | Capitale |
        |------|:--------:|
        | France | Paris |
        | Italie | Rome |
        """
        #expect(SpokenAnswerText.utterances(tldr: nil, body: table)
                == ["Pays, Capitale. France, Paris. Italie, Rome"])
    }

    @Test("Un tableau sans barre de bord est lu aussi, les cellules vides sont sautées")
    func tableWithoutOuterPipes() {
        let table = "A | B | C\n--- | --- | ---\n1 | | 3"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: table) == ["A, B, C. 1, 3"])
    }

    @Test("Un bloc de code est remplacé par « (bloc de code) », contenu non lu")
    func codeBlockIsReplaced() {
        let body = "Voici l'exemple :\n\n```swift\nlet x = 1\n\nprint(x)\n```\n\nEt voilà."
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body)
                == ["Voici l'exemple :", "(bloc de code)", "Et voilà."])
    }

    @Test("Un bloc de code collé au texte, sans ligne vide, reste un énoncé à part")
    func codeBlockGluedToText() {
        let body = "Avant\n```\nrm -rf /\n```\nAprès"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body) == ["Avant", "(bloc de code)", "Après"])
    }

    @Test("Un bloc de code jamais refermé avale la suite du texte")
    func unclosedCodeBlock() {
        let body = "Début.\n\n```\ncode\n\nsuite du code"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body) == ["Début.", "(bloc de code)"])
    }

    @Test("Deux blocs de code donnent deux énoncés")
    func twoCodeBlocks() {
        let body = "```\na\n```\n\n```\nb\n```"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body) == ["(bloc de code)", "(bloc de code)"])
    }

    @Test("Aucun énoncé vide ni fait de ponctuation seule")
    func noEmptyUtterance() {
        let body = "---\n\n[1]\n\n   \n\nVrai texte.\n\n***"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body) == ["Vrai texte."])
    }

    @Test("Texte vide : aucun énoncé")
    func emptyText() {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "").isEmpty)
        #expect(SpokenAnswerText.utterances(tldr: "", body: " \n ").isEmpty)
    }

    @Test("Pas de plafond de 400 caractères ni de phrase « La réponse complète est dans Triva »")
    func notTruncatedLikeSiri() {
        let sentence = "Ceci est une phrase de test assez longue pour remplir de la place. "
        let long = String(repeating: sentence, count: 20).trimmingCharacters(in: .whitespaces)
        let result = SpokenAnswerText.utterances(tldr: nil, body: long)
        #expect(result.count == 1)
        #expect(result[0].count > AnswerPlainText.maxSpokenLength)
        #expect(!result[0].contains(AnswerPlainText.completionSuffix))
    }

    @Test("Aucune mention « générée par IA » n'est dite (décision de Ben du 26/11)")
    func noOralAIMention() {
        let marked = AIGeneratedMarking.marked("Réponse.")
        let result = SpokenAnswerText.utterances(tldr: nil, body: "Réponse.")
        #expect(result == ["Réponse."])
        // Garde-fou : le texte marqué (copie, partage) n'est pas la source de la lecture.
        #expect(!result.joined().contains(AIGeneratedMarking.footer))
        #expect(marked.contains(AIGeneratedMarking.footer))
    }

    @Test("Le raisonnement et la liste des sources ne sont pas lus : seuls tldr et corps le sont")
    func reasoningAndSourcesAreNotRead() {
        let segments = ReasoningSegmenter.segment("<think>je réfléchis</think><tldr>Court.</tldr>Corps long.", isStreaming: false)
        let result = SpokenAnswerText.utterances(tldr: segments.tldr, body: segments.body)
        #expect(result == ["Court.", "Corps long."])
        #expect(!result.joined().contains("réfléchis"))
    }

    @Test("Les fins de ligne Windows sont traitées comme les autres")
    func windowsLineEndings() {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "Un.\r\n\r\nDeux.") == ["Un.", "Deux."])
    }
}
