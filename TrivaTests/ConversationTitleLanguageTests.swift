//
//  ConversationTitleLanguageTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 31/12/2026.
//

import Foundation
import Testing
@testable import Triva

/// Moteur factice : rend toujours le même titre et retient la consigne reçue.
private nonisolated final class FixedReplyEngine: AIGenerating, @unchecked Sendable {
    private let lock = NSLock()
    private var _prompt = ""
    private let reply: String

    init(reply: String) { self.reply = reply }

    var prompt: String { lock.withLock { _prompt } }

    func generate(prompt: String) async throws -> String {
        lock.withLock { _prompt = prompt }
        return reply
    }
}

@Suite("Langue du titre d'une conversation")
struct ConversationTitleLanguageTests {
    private func title(
        reply: String, question: String, interface: LegalLanguage = .french
    ) async -> (title: String?, prompt: String) {
        let engine = FixedReplyEngine(reply: reply)
        let writer = ConversationTitleWriter(
            appleProvider: { nil }, chosenProvider: { engine }, interfaceLanguage: interface
        )
        let title = await writer.generateTitle(for: question)
        return (title, engine.prompt)
    }

    @Test("La consigne nomme la langue de la question", arguments: [
        ("Salut, ca va ?", "French"),
        ("Pourquoi Mars est-il violet ?", "French"),
        ("How many people live in France?", "English"),
        ("Hola, ¿qué tal?", "Spanish"),
        ("¿Cuál es la capital de Japón?", "Spanish"),
        ("Wie wird das Wetter morgen in Berlin?", "German"),
        ("C'est quoi le machine learning ?", "French"),
        ("Écris un poème en anglais sur la mer", "French"),
    ])
    func promptNamesQuestionLanguage(question: String, language: String) async {
        let prompt = await title(reply: "Titre", question: question).prompt
        #expect(prompt.contains("must be written in \(language)."))
    }

    @Test("Nom propre seul : la langue de l'app", arguments: [
        (LegalLanguage.french, "French"), (.english, "English"), (.spanish, "Spanish"),
    ])
    func properNounFollowsInterface(interface: LegalLanguage, language: String) async {
        for question in ["Tokyo", "Elon Musk"] {
            let prompt = await title(reply: "Titre", question: question, interface: interface).prompt
            #expect(prompt.contains("must be written in \(language)."), "\(question)")
        }
    }

    @Test("Titre dans une autre langue que la question : refusé, le début de la question reste", arguments: [
        ("Salut, ca va ?", "Greeting in French"),
        ("Salut", "Greeting"),
        ("Comment dire bonjour en espagnol ?", "Hello in Spanish"),
        ("Écris un poème en anglais sur la mer", "Poem in English about the sea"),
        ("Tokyo", "What is Tokyo?"),
        ("C'est quoi le machine learning ?", "Machine Learning Explained"),
        ("¿Cuál es la capital de Japón?", "Capital of Japan"),
        ("How many people live in France?", "Nombre d'habitants en France"),
    ])
    func wrongLanguageIsRejected(question: String, reply: String) async {
        #expect(await title(reply: reply, question: question).title == nil)
    }

    @Test("Titre dans la bonne langue, titre court ou nom propre : gardé", arguments: [
        ("Salut, ca va ?", "Salutation"),
        ("Pourquoi Mars est-il violet ?", "Couleur violette de Mars"),
        ("How many people live in France?", "Population of France"),
        ("¿Cuál es la capital de Japón?", "Capital de Japón"),
        ("Wie wird das Wetter morgen in Berlin?", "Wetter in Berlin"),
        ("Tokyo", "Tokyo"),
        ("Parle-moi du New York Times", "New York Times"),
        ("C'est quoi le machine learning ?", "Machine learning"),
        ("Qui a réalisé La guerre des étoiles ?", "Star Wars"),
        ("Qui chante Shake It Off ?", "Taylor Swift"),
        ("Le journal américain le plus lu ?", "Histoire du New York Times"),
    ])
    func rightLanguageIsKept(question: String, reply: String) async {
        #expect(await title(reply: reply, question: question).title == reply)
    }
}
