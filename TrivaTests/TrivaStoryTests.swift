//
//  TrivaStoryTests.swift
//  TrivaTests
//
//  « Pourquoi Triva existe ? » : reconnaissance stricte de la question, réponse écrite par Ben sans IA ni réseau,
//  et aucune mention « générée par IA » sur ce texte.
//

import Foundation
import Testing
@testable import Triva

@Suite("Histoire de Triva : reconnaître la question")
struct TrivaStoryRecognitionTests {
    @Test("Formes acceptées", arguments: [
        "Pourquoi Triva existe ?",
        "Pourquoi est ce que Triva existe ?",
        "Pourquoi est-ce que Triva existe ?",
        "pourquoi triva existe",
        "POURQUOI EST CE QUE TRIVA EXISTE",
        "  Pourquoi   Triva\u{00A0}existe\u{00A0}? ",
        "Pourquoi Triva existe ???",
        "Pourquoi Triva existe…",
        "Pourquoi Triva existe-t-elle ?",
        "Pourquoi Triva existe-t-il ?",
        "Pourquoi existe Triva ?",
        "Pourquoi l'app Triva existe ?",
        "Pourquoi l’application Triva existe ?",
        "Pourquoi as-tu créé Triva ?",
        "Pourquoi as-tu fait Triva ?",
        "Pourquoi a-t-on créé Triva ?",
        "Pourquoi a-t-on fait Triva ?",
        "Pourquoi tu as créé Triva",
        "Pourquoi Triva a été créée ?",
        "Pourquoi Triva a-t-elle été créée ?",
        "Dis, pourquoi Triva existe ?",
        "Salut, pourquoi Triva existe ?",
        "Et pourquoi Triva existe ?",
        "Au fait, pourquoi est-ce que Triva existe ?",
        "Dis-moi pourquoi Triva existe.",
    ])
    func accepted(_ question: String) {
        #expect(TrivaStory.isQuestion(question))
    }

    @Test("Tout le reste suit le chemin normal", arguments: [
        "pourquoi Triva existe en version Mac ?",
        "pourquoi Triva n'existe pas sur Android ?",
        "pourquoi Trivia existe ?",
        "pourquoi Triva Social existe ?",
        "pourquoi le jeu Triva existe ?",
        "pourquoi Dieu existe ?",
        "Triva existe ?",
        "depuis quand Triva existe ?",
        "comment marche Triva ?",
        "résume : pourquoi Triva existe",
        "traduis « pourquoi Triva existe » en anglais",
        "écris un poème sur pourquoi Triva existe",
        "Pourquoi Triva existe ? Et qui est Ben ?",
        "Pourquoi Triva existe ? Pourquoi Triva existe ?",
        "Pourquoi Triva existe et comment ça marche ?",
        "Pourquoi Triva ?",
        "Pourquoi ?",
        "Pourquoi Triva",
        "Pourquoi l'app existe ?",
        "Pourquoi Triva existe-t-elle encore ?",
        "Pourquoi Triva existe toujours ?",
        "Pourquoi Triva n'existe plus ?",
        "Pourquoi est-ce que Triva plante ?",
        "Pourquoi Triva est gratuite ?",
        "Pourquoi la ville de Triva existe ?",
        "Pourquoi Trivago existe ?",
        "Pourquoi Triva et Perplexity existent ?",
        "Je me demande pourquoi Triva existe",
        "Sais-tu pourquoi Triva existe ?",
        "Pourquoi Triva existe selon Wikipédia ?",
        "\"pourquoi Triva existe\"",
        "pourquoi: Triva existe ?",
        "Pourquoi Triva 2 existe ?",
        "(pourquoi Triva existe)",
        "Pourquoi as-tu créé Triva Social ?",
        "Pourquoi a-t-on créé les trivas ?",
        "Why does Triva exist?",
        "¿Por qué existe Triva?",
        "",
    ])
    func refused(_ question: String) {
        #expect(!TrivaStory.isQuestion(question))
    }

    @Test("Avec un fichier ou une image jointe : chemin normal")
    func attachments() {
        #expect(!TrivaStory.isQuestion("Pourquoi Triva existe ?", hasAttachments: true))
    }

    @Test("Une très longue question n'est jamais reconnue")
    func tooLong() {
        #expect(!TrivaStory.isQuestion("Pourquoi Triva existe ?" + String(repeating: " ?", count: 100)))
    }

    @Test("Le texte de Ben, au mot et aux espaces près")
    func exactText() {
        #expect(TrivaStory.paragraphs.count == 5)
        #expect(TrivaStory.paragraphs[3].hasPrefix("Triva arrive plus tard\u{00A0}: il reste"))
        #expect(TrivaStory.signature == "Écrit par Ben, pas par une IA.")
    }

    @Test("Seul le texte entier est reconnu comme la réponse")
    func answerIsExact() {
        #expect(TrivaStory.isAnswer(TrivaStory.answer))
        #expect(TrivaStory.isAnswer(TrivaStory.signedAnswer))
        #expect(!TrivaStory.isAnswer(TrivaStory.paragraphs[0]))
        #expect(!TrivaStory.isAnswer(TrivaStory.answer + " Ajout."))
    }
}

@Suite("Histoire de Triva : quand la réponse quitte l'app")
struct TrivaStoryOutputTests {
    private var shared: String? { AnswerShareText.text(tldr: nil, body: TrivaStory.answer, sources: []) }

    @Test("Copier et partager : la signature, jamais la mention IA")
    func shareText() {
        #expect(shared == TrivaStory.signedAnswer)
        #expect(AIGeneratedMarking.marked(TrivaStory.signedAnswer) == TrivaStory.signedAnswer)
    }

    @Test("Glisser : le texte signé part")
    func drag() throws {
        let text = try #require(shared)
        #expect(AnswerDragPayload.text(fromShareText: text) == TrivaStory.signedAnswer)
        #expect(AnswerDragPayload.previewExcerpt(of: text) == TrivaStory.paragraphs[0])
        #expect(AnswerDragPayload.text(fromShareText: "Texte sans mention.\n\n" + TrivaStory.signature) == nil)
    }

    @Test("Presse-papiers : pas de métadonnée « généré par un modèle » pour ce texte")
    func provenance() {
        #expect(!AIProvenanceMetadata.applies(to: TrivaStory.signedAnswer))
        #expect(AIProvenanceMetadata.applies(to: AIGeneratedMarking.marked("Une réponse.")))
    }

    @Test("Lecture à voix haute : la signature à la fin")
    func speech() {
        #expect(SpokenAnswerText.utterances(tldr: nil, body: TrivaStory.answer).last == TrivaStory.signature)
        #expect(SpokenAnswerText.utterances(tldr: nil, body: "Une réponse.") == ["Une réponse."])
    }
}

/// De bout en bout : le modèle de chat répond sans moteur ni recherche.
@MainActor
@Suite("Histoire de Triva : dans le fil")
struct TrivaStoryChatTests {
    private typealias Base = ChatViewModelTests

    private struct MustNotBeCalled: Error {}

    /// Tout ce qui parle à une IA ou au réseau fait échouer le test s'il est appelé.
    private func makeViewModel(
        stores: Base.PersistenceStores? = nil,
        consent: CloudAIConsentRequest? = nil,
        offline: OfflinePlan? = nil
    ) -> ChatViewModel {
        let viewModel = ChatViewModel(
            resolveProvider: {
                Issue.record("Aucun moteur ne doit être résolu")
                throw MustNotBeCalled()
            },
            resolveFailoverManager: {
                Issue.record("Aucune recherche ne doit partir")
                throw MustNotBeCalled()
            },
            resolveOfflinePlan: { offline },
            historyStore: stores?.history,
            favoritesStore: stores?.favorites,
            resolveConsentRequest: { consent }
        )
        viewModel.storyRevealStep = .zero
        return viewModel
    }

    private func expectStory(_ viewModel: ChatViewModel) {
        let answer = viewModel.messages.last
        #expect(answer?.role == .assistant)
        #expect(answer?.text == TrivaStory.answer)
        #expect(answer?.status == .completed)
        #expect(answer?.sources.isEmpty == true)
        #expect(answer?.answeredWithoutSearch == false)
        #expect(answer?.suggestions.isEmpty == true)
        #expect(viewModel.errorDescription == nil)
        #expect(viewModel.offlineNotice == nil)
        #expect(!viewModel.isGenerating)
    }

    @Test("La réponse est le texte de Ben, sans moteur ni recherche")
    func answers() async {
        let viewModel = makeViewModel()
        await viewModel.send(query: "Pourquoi Triva existe ?")
        expectStory(viewModel)
    }

    @Test("Hors connexion, même moteur bloqué : la réponse arrive")
    func offline() async {
        let viewModel = makeViewModel(offline: .blocked(.localModelUnavailable))
        await viewModel.send(query: "Pourquoi Triva existe ?")
        expectStory(viewModel)
    }

    @Test("Moteur cloud sans accord : aucune demande de consentement pour cette seule question")
    func noConsentSheet() throws {
        let request = try #require(CloudAIConsentCatalog.request(providerID: "claude", customPresets: []))
        let viewModel = makeViewModel(consent: request)
        #expect(!viewModel.requestConsent(resuming: .send(query: "Pourquoi Triva existe ?")))
        #expect(!viewModel.requestConsent(resuming: .suggestion("Pourquoi Triva existe ?")))
        #expect(viewModel.pendingConsent == nil)
        #expect(viewModel.requestConsent(resuming: .send(query: "Pourquoi Dieu existe ?")))
    }

    @Test("La conversation est enregistrée, titrée par la question, et se rouvre à l'identique")
    func persisted() async throws {
        let stores = try Base.PersistenceStores()
        let viewModel = makeViewModel(stores: stores)
        await viewModel.send(query: "Pourquoi Triva existe ?")
        let id = try #require(viewModel.currentConversationID)
        #expect(viewModel.titleRequest == nil)

        let stored = try #require(try stores.history.conversation(with: id))
        #expect(stored.title == "Pourquoi Triva existe ?")

        let reopened = makeViewModel(stores: stores)
        #expect(reopened.loadConversation(id: id))
        expectStory(reopened)
    }

    @Test("Stop pendant l'apparition : le texte entier reste, jamais un morceau sous l'avertissement IA")
    func stopKeepsWholeText() async throws {
        let stores = try Base.PersistenceStores()
        let viewModel = makeViewModel(stores: stores)
        viewModel.storyRevealStep = .seconds(5)
        viewModel.startSend(query: "Pourquoi Triva existe ?")
        await Base().waitUntil("le début est affiché") { viewModel.messages.last?.text.isEmpty == false }
        #expect(viewModel.messages.last?.text != TrivaStory.answer)
        viewModel.stop()
        await viewModel.sendTask?.value
        expectStory(viewModel)
        let id = try #require(viewModel.currentConversationID)
        let stored = try #require(try stores.history.conversation(with: id))
        #expect(stored.orderedMessages.last?.text == TrivaStory.answer)
    }

    @Test("La question suivante de la même discussion repasse par le chemin normal")
    func nextQuestionIsNormal() async {
        let provider = Base.MockStreamingAIGenerating(chunks: ["Une réponse."])
        let viewModel = Base().makeViewModel(resolveProvider: { provider })
        viewModel.storyRevealStep = .zero
        await viewModel.send(query: "Pourquoi Triva existe ?")
        #expect(provider.receivedStreamPrompts.isEmpty)
        await viewModel.send(query: "Pourquoi Dieu existe ?")
        #expect(viewModel.messages.last?.text == "Une réponse.")
        #expect(provider.receivedStreamPrompts.count == 1)
    }
}

/// Siri et Raccourcis : la réponse signée, même sans moteur prêt ni accord.
@MainActor
@Suite("Histoire de Triva : sans fenêtre")
struct TrivaStoryHeadlessTests {
    private struct NoKeys: APIKeyStoring {
        func apiKey(account: String) throws -> String? { nil }
        func save(apiKey: String, account: String) throws {}
        func deleteAPIKey(account: String) throws {}
    }

    private func makeStores() throws -> TrivaSharedStores {
        let defaults = try #require(TestDefaults.suite(named: "test.story.\(UUID().uuidString)"))
        return TrivaSharedStores(
            userDefaults: defaults,
            container: try TrivaModelContainer.makeInMemory(),
            searchInstances: CustomInstanceStore(defaultInstances: [URL(string: "https://searx.example")!], userDefaults: defaults),
            keyStore: NoKeys()
        )
    }

    @Test("Sans moteur choisi ni écran d'information lu : la question est répondue, signée")
    func headless() async throws {
        let setup = HeadlessQuestionSetup.prepare(
            stores: try makeStores(), responseMode: nil, noticeAcknowledged: false, platform: .iOS,
            question: "Pourquoi Triva existe ?"
        )
        #expect(setup.decision == .run(.standard))
        let runner = try #require(setup.runner)

        let outcome = await runner.run(question: "Pourquoi Triva existe ?") { _ in }

        guard case .answered(let answer) = outcome else {
            Issue.record("Réponse attendue, obtenu \(outcome)")
            return
        }
        #expect(answer.text == TrivaStory.signedAnswer)
        #expect(answer.spoken == TrivaStory.signedAnswer)
        #expect(answer.sourceLinks.isEmpty)
    }

    @Test("Une autre question garde les règles habituelles")
    func otherQuestion() throws {
        let setup = HeadlessQuestionSetup.prepare(
            stores: try makeStores(), responseMode: nil, noticeAcknowledged: false, question: "Pourquoi Dieu existe ?"
        )
        #expect(setup.decision == .needsAINotice)
        #expect(setup.runner == nil)
    }
}
