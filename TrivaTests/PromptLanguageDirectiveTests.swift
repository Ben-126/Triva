//
//  PromptLanguageDirectiveTests.swift
//  TrivaTests
//
//  Mission V1 (2.6) : la réponse suit la langue de la question, pas celle des consignes ni des sources.
//  Constat sur simulateur : une question en anglais ou en espagnol recevait une réponse en français
//  quand les sources étaient en français.
//

import Foundation
import Testing
@testable import Triva

@MainActor
@Suite("Consigne de langue de la réponse")
struct PromptLanguageDirectiveTests {
    // MARK: - languageDirective : logique pure

    @Test("Question en anglais : la consigne nomme l'anglais")
    func englishQuestionNamesEnglish() {
        let line = PromptTemplates.languageDirective(for: "Search for the price of a ticket to the Eiffel Tower")

        #expect(line.contains("anglais"))
        #expect(line.hasSuffix("\n"))
    }

    @Test("Question en espagnol : la consigne nomme l'espagnol")
    func spanishQuestionNamesSpanish() {
        let line = PromptTemplates.languageDirective(for: "Busca el precio de una entrada para la Torre Eiffel")

        #expect(line.contains("espagnol"))
    }

    @Test("Question en français : aucune consigne (les gabarits restent identiques)")
    func frenchQuestionAddsNothing() {
        #expect(PromptTemplates.languageDirective(for: "Cherche le prix d'un billet pour la tour Eiffel") == "")
    }

    @Test("Texte trop court ou ambigu : aucune consigne", arguments: ["", "   ", "OK", "Triva", "12*3"])
    func ambiguousTextAddsNothing(text: String) {
        #expect(PromptTemplates.languageDirective(for: text) == "")
    }

    @Test("La consigne réserve le cas d'une autre langue demandée explicitement")
    func directiveKeepsTheExplicitLanguageException() {
        let line = PromptTemplates.languageDirective(for: "Search for the price of a ticket to the Eiffel Tower")

        #expect(line.contains("explicitement"))
    }

    // MARK: - Les deux gabarits la reçoivent ; en français, ils ne changent pas

    @Test("Rédaction : la consigne précède la question anglaise")
    func writerPromptCarriesTheDirective() {
        let query = "Search for the price of a ticket to the Eiffel Tower"
        let prompt = PromptTemplates.writerPrompt(query: query, sources: [], mode: .quick)

        let directive = PromptTemplates.languageDirective(for: query)
        #expect(!directive.isEmpty)
        #expect(prompt.contains("\(directive)Question de l'utilisateur : \(query)"))
    }

    @Test("Conversation : la consigne précède la question espagnole")
    func conversationPromptCarriesTheDirective() {
        let query = "Escríbeme un poema corto sobre el mar"
        let prompt = PromptTemplates.conversationPrompt(query: query, mode: .quick)

        #expect(prompt.contains("espagnol"))
        #expect(prompt.contains("Question de l'utilisateur : \(query)"))
    }

    @Test("Question française : aucune ligne « Langue de la question » dans les deux gabarits")
    func frenchPromptsHaveNoDirective() {
        let query = "Quel est le prix d'un billet pour la tour Eiffel ?"

        #expect(!PromptTemplates.writerPrompt(query: query, sources: [], mode: .quick).contains("Langue de la question"))
        #expect(!PromptTemplates.conversationPrompt(query: query, mode: .quick).contains("Langue de la question"))
    }
}
