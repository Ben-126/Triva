//
//  QuestionLanguageIdentifierTests.swift
//  TrivaTests
//
//  W30 (suite) : la langue de la RECHERCHE suit la même règle que la langue de la réponse.
//

import Testing
@testable import Triva

@Suite("Langue de la question pour la recherche web")
struct QuestionLanguageIdentifierTests {
    @Test("Une salutation courte en français ne cherche plus en catalan", arguments: ["Salut, ça va", "Salut", "ça va ?"])
    func shortFrenchGreeting(query: String) {
        #expect(QuestionLanguageIdentifier(interfaceLanguage: .french).dominantLanguage(of: query) == "fr")
    }

    @Test("Les langues gérées et une vraie phrase étrangère gardent leur langue")
    func clearLanguages() {
        let identifier = QuestionLanguageIdentifier(interfaceLanguage: .french)
        #expect(identifier.dominantLanguage(of: "Hola, ¿qué tal estás hoy?") == "es")
        #expect(identifier.dominantLanguage(of: "What is the tallest mountain in Europe?") == "en")
        #expect(identifier.dominantLanguage(of: "Wie hoch ist der höchste Berg in Deutschland?") == "de")
    }

    @Test("Texte vide : aucune langue, la chaîne prend son repli")
    func emptyText() {
        #expect(QuestionLanguageIdentifier().dominantLanguage(of: "   ") == nil)
    }

    @Test("La chaîne de recherche utilise cette règle par défaut")
    func chainDefault() {
        #expect(PromptTemplates.questionLanguageCode(for: "Salut, ça va", interfaceLanguage: .spanish) != "ca")
    }
}
