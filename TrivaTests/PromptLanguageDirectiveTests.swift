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

    @Test("Texte trop court ou ambigu, interface française : aucune consigne", arguments: ["", "   ", "OK", "Triva", "12*3"])
    func ambiguousTextAddsNothing(text: String) {
        #expect(PromptTemplates.languageDirective(for: text, interfaceLanguage: .french) == "")
    }

    @Test("La consigne réserve le cas d'une autre langue demandée explicitement")
    func directiveKeepsTheExplicitLanguageException() {
        let line = PromptTemplates.languageDirective(for: "Search for the price of a ticket to the Eiffel Tower")

        #expect(line.contains("explicitement"))
    }

    // MARK: - Langue incertaine : on prend celle de l'INTERFACE (V2, 2.6, W29)

    /// Un mot seul, un nom propre, un calcul : `NLLanguageRecognizer` n'est pas sûr à 0,75.
    nonisolated private static let uncertainQuestions = ["Tokyo", "Triva", "12*3", "OK"]

    @Test("Question incertaine, interface anglaise : la réponse suit l'anglais", arguments: uncertainQuestions)
    func uncertainQuestionFollowsEnglishInterface(text: String) {
        let line = PromptTemplates.languageDirective(for: text, interfaceLanguage: .english)

        #expect(line.contains("anglais"))
        #expect(line.contains("explicitement"))
        #expect(line.hasSuffix("\n"))
    }

    @Test("Question incertaine, interface espagnole : la réponse suit l'espagnol", arguments: uncertainQuestions)
    func uncertainQuestionFollowsSpanishInterface(text: String) {
        #expect(PromptTemplates.languageDirective(for: text, interfaceLanguage: .spanish).contains("espagnol"))
    }

    @Test("Question incertaine, interface française : aucune consigne (gabarits inchangés)", arguments: uncertainQuestions)
    func uncertainQuestionInFrenchInterfaceAddsNothing(text: String) {
        #expect(PromptTemplates.languageDirective(for: text, interfaceLanguage: .french) == "")
    }

    @Test("Question française nette : elle reste en français, même dans une interface anglaise ou espagnole",
          arguments: [LegalLanguage.english, .spanish])
    func clearFrenchQuestionStaysFrench(interface: LegalLanguage) {
        let query = "Cherche le prix d'un billet pour la tour Eiffel"

        #expect(PromptTemplates.languageDirective(for: query, interfaceLanguage: interface) == "")
    }

    @Test("Question nette dans une autre langue que l'interface : la langue de la question l'emporte")
    func clearQuestionBeatsInterface() {
        let english = PromptTemplates.languageDirective(
            for: "Search for the price of a ticket to the Eiffel Tower", interfaceLanguage: .spanish)
        let spanish = PromptTemplates.languageDirective(
            for: "Busca el precio de una entrada para la Torre Eiffel", interfaceLanguage: .english)

        #expect(english.contains("anglais") && !english.contains("espagnol"))
        #expect(spanish.contains("espagnol") && !spanish.contains("anglais"))
    }

    @Test("Question vide : rien à répondre, aucune consigne, quelle que soit l'interface", arguments: ["", "   \n"])
    func emptyQuestionAddsNothingInAnyInterface(text: String) {
        for interface in LegalLanguage.allCases {
            #expect(PromptTemplates.languageDirective(for: text, interfaceLanguage: interface) == "")
        }
    }

    @Test("Suggestions : même règle (nom de langue, ou nil pour le français)")
    func questionLanguageNameFollowsTheSameRule() {
        #expect(PromptTemplates.questionLanguageName(for: "Tokyo", interfaceLanguage: .english) == "anglais")
        #expect(PromptTemplates.questionLanguageName(for: "Tokyo", interfaceLanguage: .spanish) == "espagnol")
        #expect(PromptTemplates.questionLanguageName(for: "Tokyo", interfaceLanguage: .french) == nil)
        #expect(PromptTemplates.questionLanguageName(for: "Quel est le prix d'un billet ?", interfaceLanguage: .english) == nil)
    }

    // MARK: - Question courte ou ambiguë : jamais une langue voisine improbable (W30, iPhone)

    /// Constat sur l'iPhone de Ben : « Salut, ça va » → réponse en catalan (`NLLanguageRecognizer` : catalan à 0,82).
    nonisolated private static let shortFrenchGreetings = [
        "Salut, ça va", "Salut", "ça va ?", "Salut ça va ?",
        // Sans cédille, `NLLanguageRecognizer` lit du roumain à 0,98.
        "Salut, ca va ?", "ca va ?", "Coucou ca va", "Bonjour, ca va ?",
    ]

    @Test("Salutation française courte, interface française : réponse en français (aucune consigne)",
          arguments: shortFrenchGreetings)
    func shortFrenchGreetingStaysFrench(text: String) {
        #expect(PromptTemplates.languageDirective(for: text, interfaceLanguage: .french) == "")
    }

    @Test("Salutation française courte : jamais le catalan ni le roumain, quelle que soit l'interface",
          arguments: shortFrenchGreetings, LegalLanguage.allCases)
    func shortFrenchGreetingIsNeverCatalan(text: String, interface: LegalLanguage) {
        let line = PromptTemplates.languageDirective(for: text, interfaceLanguage: interface)
        #expect(!line.contains("catalan"))
        #expect(!line.contains("roumain"))
    }

    @Test("« Salut, ça va » est reconnu français même dans une interface anglaise ou espagnole",
          arguments: [LegalLanguage.english, .spanish])
    func frenchGreetingBeatsInterface(interface: LegalLanguage) {
        #expect(PromptTemplates.languageDirective(for: "Salut, ça va", interfaceLanguage: interface) == "")
    }

    @Test("Salutation espagnole courte : espagnol, même dans une interface française")
    func shortSpanishGreetingIsSpanish() {
        let line = PromptTemplates.languageDirective(for: "Hola, ¿qué tal?", interfaceLanguage: .french)
        #expect(line.contains("Langue de la question : espagnol"))
    }

    @Test("Salutation anglaise courte : anglais, même dans une interface française")
    func shortEnglishGreetingIsEnglish() {
        let line = PromptTemplates.languageDirective(for: "Hi, how are you", interfaceLanguage: .french)
        #expect(line.contains("Langue de la question : anglais"))
    }

    @Test("Un seul mot d'une autre langue (« Non », lu italien) : la langue de l'interface", arguments: LegalLanguage.allCases)
    func singleForeignLookingWordFollowsInterface(interface: LegalLanguage) {
        let line = PromptTemplates.languageDirective(for: "Non", interfaceLanguage: interface)
        #expect(!line.contains("italien"))
        #expect(!line.contains("Langue de la question"))
    }

    @Test("Vraie question dans une langue non gérée par l'interface : sa langue est gardée", arguments: [
        ("Quin temps farà demà a Barcelona i quines activitats es poden fer amb nens?", "catalan"),
        ("Wie wird das Wetter morgen in Berlin und was kann man mit Kindern unternehmen?", "allemand"),
        ("Che tempo farà domani a Roma e cosa si può fare con i bambini?", "italien"),
        ("Hallo, wie geht's?", "allemand"),
        ("Salut, ce faci?", "roumain"),
        ("東京の天気はどうですか?", "japonais"),
    ])
    func clearOtherLanguageIsKept(text: String, languageName: String) {
        for interface in LegalLanguage.allCases {
            let line = PromptTemplates.languageDirective(for: text, interfaceLanguage: interface)
            #expect(line.contains("Langue de la question : \(languageName)"), "interface \(interface)")
        }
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
