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
    enum Behavior { case reply(String), fail, hang, ignoresCancellation }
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
        case .ignoresCancellation:
            // Un moteur qui ne regarde jamais l'annulation : rend la main 3 s plus tard, quoi qu'il arrive.
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 3) { continuation.resume() }
            }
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
            ("Voici un titre :\nPrix du pain", "Prix du pain"),
            ("Here is a title:\n\"Bread prices\"", "Bread prices"),
            ("Voici un titre ：\n\n  Météo à Lyon  ", "Météo à Lyon"),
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
        #expect(ConversationTitleCleaner.clean("Voici un titre :") == nil)
        #expect(ConversationTitleCleaner.clean("Here is a title:\n\n") == nil)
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

    @Test("Délai STRICT : un moteur qui ignore l'annulation ne retarde pas le retour")
    func strictTimeoutWithStubbornEngine() async {
        let stubborn = TitleStub(.ignoresCancellation)
        let start = ContinuousClock.now
        let title = await writer(apple: stubborn, chosen: nil, timeout: .milliseconds(100)).generateTitle(for: "question")
        #expect(title == nil)
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    @Test("Annulation de l'appelant : retour immédiat, même si le moteur ignore l'annulation")
    func callerCancellationReturnsAtOnce() async {
        let stubborn = TitleStub(.ignoresCancellation)
        let titleWriter = writer(apple: stubborn, chosen: nil, timeout: .seconds(20))
        let start = ContinuousClock.now
        let task = Task { await titleWriter.generateTitle(for: "question") }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()
        #expect(await task.value == nil)
        #expect(ContinuousClock.now - start < .seconds(2))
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

    @Test("MLX : seulement un modèle DÉJÀ en mémoire, jamais de chargement pour un titre")
    func mlxOnlyWhenResident() async throws {
        let stores = try makeStores()
        stores.mlxSelection.selectedModelID = "small"
        let session = SearchSession(engine: .mlxLocal, stores: stores)
        let model = FakeLocalModel(name: "small")

        #expect(await session.chosenProviderForTitle() == nil)
        #expect(model.loadCount == 0)

        _ = try await stores.mlxProviderPool.preparedModel(id: "small", requester: UUID()) { model }
        #expect(model.loadCount == 1)
        #expect(await session.chosenProviderForTitle() != nil)
        #expect(model.loadCount == 1)

        // Autre modèle sélectionné que celui en mémoire : rien, et aucun chargement.
        stores.mlxSelection.selectedModelID = "other"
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

private nonisolated final class RecordingTitleGenerator: ConversationTitleGenerating, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    private var _cancelled = 0
    let hangsFirstCall: Bool
    init(hangsFirstCall: Bool) { self.hangsFirstCall = hangsFirstCall }
    var calls: Int { lock.withLock { _calls } }
    var cancelledCalls: Int { lock.withLock { _cancelled } }

    func generateTitle(for question: String) async -> String? {
        let number = lock.withLock { _calls += 1; return _calls }
        if hangsFirstCall, number == 1 {
            try? await Task.sleep(for: .seconds(30))
            if Task.isCancelled { lock.withLock { _cancelled += 1 }; return nil }
        }
        return "Titre IA \(number)"
    }
}

extension ChatViewModelTests {
    @Test("Titre en cours quand la question suivante arrive : annulé, puis relancé après l'échange suivant")
    func titleCancelledByNextQuestionThenRetried() async throws {
        let stores = try PersistenceStores()
        let generator = RecordingTitleGenerator(hangsFirstCall: true)
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: generator
        )
        await viewModel.send(query: "Première question")
        await waitUntil("1er titre lancé") { generator.calls == 1 }
        #expect(viewModel.titleTask != nil)

        await viewModel.send(query: "Seconde question")
        await waitUntil("titre relancé") { generator.calls == 2 }
        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Titre IA 2" }
        #expect(generator.cancelledCalls == 1)
        #expect(viewModel.titleRequest == nil)
    }

    @Test("Stop : le titre en cours est annulé et ne sera plus demandé")
    func stopCancelsTitle() async throws {
        let stores = try PersistenceStores()
        let generator = RecordingTitleGenerator(hangsFirstCall: true)
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: generator
        )
        await viewModel.send(query: "Première question")
        await waitUntil("1er titre lancé") { generator.calls == 1 }
        viewModel.stop()
        #expect(viewModel.titleTask == nil)
        #expect(viewModel.titleRequest == nil)
        await viewModel.send(query: "Seconde question")
        try await Task.sleep(for: .milliseconds(100))
        #expect(generator.calls == 1)
        let conversation = try #require(try stores.onlyConversation())
        #expect(conversation.title == "Première question")
    }

    @Test("Nouvelle conversation : le titre en cours est annulé")
    func newConversationCancelsTitle() async throws {
        let generator = RecordingTitleGenerator(hangsFirstCall: true)
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: try PersistenceStores(),
            titleGenerator: generator
        )
        await viewModel.send(query: "Première question")
        await waitUntil("1er titre lancé") { generator.calls == 1 }
        viewModel.startNewConversation()
        #expect(viewModel.titleTask == nil)
        #expect(viewModel.titleRequest == nil)
    }
}

extension ChatViewModelTests {
    /// Première question en cours, début affiché.
    private func streamingFirstQuestion(
        _ viewModel: ChatViewModel,
        _ aiProvider: ControllableStreamingAIGenerating
    ) async -> AsyncThrowingStream<String, Error>.Continuation? {
        viewModel.startSend(query: "Première question")
        guard let continuation = await waitForContinuation(aiProvider) else { return nil }
        continuation.yield("Le début")
        await waitUntil("début affiché") { viewModel.messages.last?.text == "Le début" }
        return continuation
    }

    @Test("Stop PENDANT la première réponse : le titre n'est jamais demandé")
    func stopDuringFirstAnswerNeverAsksForTitle() async throws {
        let aiProvider = ControllableStreamingAIGenerating()
        let generator = RecordingTitleGenerator(hangsFirstCall: false)
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: try PersistenceStores(), titleGenerator: generator)
        guard await streamingFirstQuestion(viewModel, aiProvider) != nil else { return }

        viewModel.stop()
        await waitUntil("échange terminé") { !viewModel.isGenerating }
        try await Task.sleep(for: .milliseconds(100))

        #expect(generator.calls == 0)
        #expect(viewModel.titleRequest == nil)
    }

    @Test("Première réponse en échec : pas de titre ; la relance réussie le fait écrire")
    func failedFirstAnswerThenRerunWritesTitle() async throws {
        let stores = try PersistenceStores()
        let aiProvider = ControllableStreamingAIGenerating()
        let generator = RecordingTitleGenerator(hangsFirstCall: false)
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: stores, titleGenerator: generator)
        guard let continuation = await streamingFirstQuestion(viewModel, aiProvider) else { return }
        continuation.finish(throwing: MockError.midStreamFailure)
        await waitUntil("échec constaté") { viewModel.messages.last?.status == .failed && !viewModel.isGenerating }
        #expect(generator.calls == 0)

        let rerun = Task { await viewModel.rerunAnswer(at: 1, questionIndex: 0, mode: .quick) }
        await waitUntil("second flux ouvert") { aiProvider.receivedPrompts.count == 2 }
        aiProvider.continuation?.yield("La réponse")
        aiProvider.continuation?.finish()
        await rerun.value

        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Titre IA 1" }
        #expect(generator.calls == 1)
    }

    @Test("Relance pendant l'écriture du titre : annulé, puis réécrit après la nouvelle réponse")
    func rerunCancelsThenRewritesTitle() async throws {
        let stores = try PersistenceStores()
        let generator = RecordingTitleGenerator(hangsFirstCall: true)
        let viewModel = makeViewModel(
            resolveProvider: { MockStreamingAIGenerating(chunks: ["Tokyo"]) },
            stores: stores,
            titleGenerator: generator
        )
        await viewModel.send(query: "Première question")
        await waitUntil("1er titre lancé") { generator.calls == 1 }

        await viewModel.rerunAnswer(at: 1, questionIndex: 0, mode: .quick)

        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Titre IA 2" }
        #expect(generator.cancelledCalls == 1)
    }

    @Test("Première réponse coupée par l'arrière-plan puis reprise toute seule : le titre est écrit")
    func backgroundInterruptionKeepsTitleRequest() async throws {
        let stores = try PersistenceStores()
        let aiProvider = ControllableStreamingAIGenerating()
        let generator = RecordingTitleGenerator(hangsFirstCall: false)
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: stores, titleGenerator: generator)
        guard await streamingFirstQuestion(viewModel, aiProvider) != nil else { return }

        await viewModel.stopBecauseAppLeftForeground(timeout: .seconds(3))
        #expect(generator.calls == 0)
        viewModel.resumeAfterBackgroundInterruption()
        await waitUntil("second flux ouvert") { aiProvider.receivedPrompts.count == 2 }
        aiProvider.continuation?.yield("La réponse entière")
        aiProvider.continuation?.finish()

        let conversation = try #require(try stores.onlyConversation())
        await waitUntil("titre IA appliqué") { conversation.title == "Titre IA 1" }
        #expect(generator.calls == 1)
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
