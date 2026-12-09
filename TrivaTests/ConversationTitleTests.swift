//
//  ConversationTitleTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 09/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// Titres de conversation écrits par une IA (mission T1).

private nonisolated enum TitleStubError: Error { case failed }

private nonisolated final class TitleStub: AIGenerating, @unchecked Sendable {
    enum Behavior { case reply(String), fail, hang }
    private let lock = NSLock()
    private var _calls = 0
    private var _lastPrompt: String?
    let behavior: Behavior

    init(_ behavior: Behavior) { self.behavior = behavior }

    var calls: Int { lock.withLock { _calls } }
    var lastPrompt: String? { lock.withLock { _lastPrompt } }

    func generate(prompt: String) async throws -> String {
        lock.withLock { _calls += 1; _lastPrompt = prompt }
        switch behavior {
        case .reply(let text): return text
        case .fail: throw TitleStubError.failed
        case .hang:
            try await Task.sleep(for: .seconds(30))
            return "trop tard"
        }
    }
}

private nonisolated struct FixedTitleGenerator: ConversationTitleGenerating {
    let title: String?
    func generateTitle(for question: String) async -> String? { title }
}

struct ConversationTitleCleanerTests {
    @Test("Nettoyage : guillemets, point final, libellé, ligne unique, longueur",
          arguments: [
            ("« Nombre d'habitants en France »", "Nombre d'habitants en France"),
            ("\"Capitale du Japon\".", "Capitale du Japon"),
            ("Titre : Météo à Lyon", "Météo à Lyon"),
            ("**Recette de crêpes**", "Recette de crêpes"),
            ("Première ligne\nDeuxième ligne", "Première ligne"),
            ("\n\n  Population mondiale  \n", "Population mondiale"),
            ("Nombre d'habitants...", "Nombre d'habitants"),
          ])
    func cleans(raw: String, expected: String) {
        #expect(ConversationTitleCleaner.clean(raw) == expected)
    }

    @Test("Sortie vide ou absurde : nil")
    func rejectsAbsurdOutput() {
        #expect(ConversationTitleCleaner.clean("") == nil)
        #expect(ConversationTitleCleaner.clean("   \n  ") == nil)
        #expect(ConversationTitleCleaner.clean("\"\"") == nil)
        #expect(ConversationTitleCleaner.clean("...") == nil)
        #expect(ConversationTitleCleaner.clean("Z") == nil)
        #expect(ConversationTitleCleaner.clean(String(repeating: "mot ", count: 60)) == nil)
        #expect(ConversationTitleCleaner.clean(ConversationTitleBuilder.fallbackTitle) == nil)
    }

    @Test("Un titre trop long est coupé à 60 caractères au plus")
    func capsLength() throws {
        let raw = "Comparaison détaillée des mécanismes de dilatation thermique des métaux courants"
        let title = try #require(ConversationTitleCleaner.clean(raw))
        #expect(title.count <= ConversationTitleBuilder.maxTitleLength)
    }
}

struct ConversationTitleWriterTests {
    private func writer(
        apple: TitleStub?, chosen: TitleStub?, timeout: Duration = .seconds(5)
    ) -> ConversationTitleWriter {
        ConversationTitleWriter(
            appleProvider: { apple },
            chosenProvider: { chosen },
            timeout: timeout
        )
    }

    @Test("Apple Intelligence disponible : c'est lui qui écrit, le moteur choisi n'est pas appelé")
    func appleFirst() async {
        let apple = TitleStub(.reply("Nombre d'habitants en France"))
        let chosen = TitleStub(.reply("autre"))
        let title = await writer(apple: apple, chosen: chosen).generateTitle(for: "Combien y a-t-il d'habitants en France ?")
        #expect(title == "Nombre d'habitants en France")
        #expect(apple.calls == 1)
        #expect(chosen.calls == 0)
    }

    @Test("Apple Intelligence indisponible : le moteur choisi écrit")
    func chosenWhenAppleUnavailable() async {
        let chosen = TitleStub(.reply("Capitale du Japon"))
        let title = await writer(apple: nil, chosen: chosen).generateTitle(for: "Quelle est la capitale du Japon ?")
        #expect(title == "Capitale du Japon")
        #expect(chosen.calls == 1)
    }

    @Test("Apple Intelligence disponible mais en échec : un seul essai, le moteur choisi n'est pas appelé")
    func noSecondAttemptAfterAppleFailure() async {
        let apple = TitleStub(.fail)
        let chosen = TitleStub(.reply("ne doit pas servir"))
        let title = await writer(apple: apple, chosen: chosen).generateTitle(for: "question")
        #expect(title == nil)
        #expect(chosen.calls == 0)
    }

    @Test("Aucun moteur : nil")
    func noEngine() async {
        #expect(await writer(apple: nil, chosen: nil).generateTitle(for: "question") == nil)
    }

    @Test("Erreur, sortie vide, question vide : nil")
    func failuresGiveNil() async {
        #expect(await writer(apple: nil, chosen: TitleStub(.fail)).generateTitle(for: "question") == nil)
        #expect(await writer(apple: nil, chosen: TitleStub(.reply("  \n"))).generateTitle(for: "question") == nil)
        let apple = TitleStub(.reply("Titre"))
        #expect(await writer(apple: apple, chosen: nil).generateTitle(for: "   ") == nil)
        #expect(apple.calls == 0)
    }

    @Test("Délai dépassé : nil, sans attendre le modèle")
    func timeoutGivesNil() async {
        let slow = TitleStub(.hang)
        let start = ContinuousClock.now
        let title = await writer(apple: slow, chosen: nil, timeout: .milliseconds(100)).generateTitle(for: "question")
        #expect(title == nil)
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test("La question est tronquée dans la consigne")
    func promptTruncatesQuestion() async {
        let apple = TitleStub(.reply("Titre"))
        let long = String(repeating: "a", count: 5_000)
        _ = await writer(apple: apple, chosen: nil).generateTitle(for: long)
        #expect((apple.lastPrompt?.count ?? .max) < ConversationTitleWriter.maxQuestionCharacters + 500)
    }
}

private struct TitleKeyStore: APIKeyStoring {
    func apiKey(account: String) throws -> String? { "sk-test" }
    func save(apiKey: String, account: String) throws {}
    func deleteAPIKey(account: String) throws {}
}

@MainActor
struct ConversationTitleSessionTests {
    private func makeStores() throws -> TrivaSharedStores {
        let defaults = UserDefaults(suiteName: "ConversationTitleSessionTests-\(UUID().uuidString)")!
        return TrivaSharedStores(
            userDefaults: defaults,
            container: try TrivaModelContainer.makeInMemory(),
            searchInstances: CustomInstanceStore(defaultInstances: [URL(string: "https://searx.example")!], userDefaults: defaults),
            keyStore: TitleKeyStore()
        )
    }

    @Test("Cloud sans accord déjà donné : aucun moteur pour le titre, donc aucun appel cloud")
    func cloudWithoutConsentGivesNoProvider() async throws {
        let stores = try makeStores()
        stores.cloudSelection.selection = CloudProviderSelection(providerID: "claude", model: "claude-sonnet-5")
        let session = SearchSession(engine: .cloudBYOK, stores: stores)
        #expect(await session.chosenProviderForTitle() == nil)

        stores.cloudConsent.grant(providerID: "claude")
        #expect(await session.chosenProviderForTitle() != nil)

        stores.cloudConsent.revoke(providerID: "claude")
        #expect(await session.chosenProviderForTitle() == nil)
    }

    @Test("Moteur Apple Intelligence choisi : pas de second moteur pour le titre")
    func appleEngineHasNoSecondChoice() async throws {
        let session = SearchSession(engine: .appleIntelligence, stores: try makeStores())
        #expect(await session.chosenProviderForTitle() == nil)
    }
}

extension ChatViewModelTests {
    @Test("Titre IA : remplace le titre provisoire après la réponse et incrémente la révision")
    func generatedTitleReplacesProvisionalTitle() async throws {
        let stores = try PersistenceStores()
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: FixedTitleGenerator(title: "Capitale du Japon")
        )
        await viewModel.send(query: "Quelle est la capitale du Japon, s'il te plaît ?")
        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Capitale du Japon" }
        #expect(conversation.title == "Capitale du Japon")
    }

    @Test("Titre IA absent : le titre reste le début de la question")
    func noGeneratedTitleKeepsProvisionalTitle() async throws {
        let stores = try PersistenceStores()
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: FixedTitleGenerator(title: nil)
        )
        await viewModel.send(query: "Quelle est la capitale du Japon ?")
        try await Task.sleep(for: .milliseconds(100))
        let conversation = try #require(try stores.onlyConversation())
        #expect(conversation.title == "Quelle est la capitale du Japon ?")
    }

    @Test("Une deuxième question ne relance pas l'écriture du titre")
    func secondQuestionDoesNotRewriteTitle() async throws {
        let stores = try PersistenceStores()
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: FixedTitleGenerator(title: "Titre IA")
        )
        await viewModel.send(query: "Première question")
        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Titre IA" }
        try stores.history.rename(conversation, to: "Mon titre")
        await viewModel.send(query: "Seconde question")
        try await Task.sleep(for: .milliseconds(100))
        #expect(conversation.title == "Mon titre")
    }
}

@MainActor
struct GeneratedTitleStoreTests {
    private func makeStore() throws -> ChatHistoryStore {
        ChatHistoryStore(container: try TrivaModelContainer.makeInMemory(), locale: Locale(identifier: "fr_FR"))
    }

    @Test("Le titre est remplacé, la révision monte, l'activité ne change pas")
    func replacesAndPropagates() throws {
        let store = try makeStore()
        let date = Date(timeIntervalSince1970: 1_000)
        let conversation = try store.createConversation(firstQuestion: "Combien d'habitants en France ?", now: date)
        let provisional = conversation.title
        let revision = store.revision

        let applied = try store.applyGeneratedTitle("Nombre d'habitants en France", toConversationWith: conversation.id, replacing: provisional)

        #expect(applied)
        #expect(conversation.title == "Nombre d'habitants en France")
        #expect(conversation.updatedAt == date)
        #expect(store.revision == revision + 1)
    }

    @Test("Un renommage de l'utilisateur gagne toujours")
    func userRenameWins() throws {
        let store = try makeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: .now)
        let provisional = conversation.title
        try store.rename(conversation, to: "Mon titre")
        let applied = try store.applyGeneratedTitle("Titre IA", toConversationWith: conversation.id, replacing: provisional)
        #expect(!applied)
        #expect(conversation.title == "Mon titre")
    }

    @Test("Conversation supprimée entre-temps : rien n'est écrit")
    func deletedConversation() throws {
        let store = try makeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: .now)
        let id = conversation.id
        try store.delete(conversation)
        #expect(try store.applyGeneratedTitle("Titre IA", toConversationWith: id, replacing: "Question") == false)
    }
}
