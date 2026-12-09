//
//  OfflineFallbackTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation
import Synchronization
import Testing
@testable import Triva

// Bug du 09/12 (iPhone réel, mode Avion, Apple Intelligence) : le bandeau annonçait « Hors connexion :
// le modèle répond sans recherche », mais la réponse échouait sur « Pas de connexion à internet ». Le
// moniteur réseau ne disait pas `.offline` au moment de l'envoi : l'orchestrateur a cherché sur le web,
// la recherche a échoué faute de réseau, et l'erreur est remontée au lieu d'une réponse sans recherche.
// Ces tests figent le repli : moteur local + recherche « appareil sans réseau » = réponse sans source.

// MARK: - Doublures

/// Client SearXNG qui lève toujours la même erreur réseau, et compte ses appels.
private final class FailingSearXNGClient: SearXNGSearching, Sendable {
    private let calls = Mutex(0)
    private let error: URLError

    init(_ code: URLError.Code = .notConnectedToInternet) {
        self.error = URLError(code)
    }

    var callCount: Int { calls.withLock { $0 } }

    func search(query: String, options: SearXNGSearchOptions, instance: URL) async throws -> SearXNGSearchResponse {
        calls.withLock { $0 += 1 }
        throw error
    }
}

/// Modèle local factice : une classification fixe (recherche web demandée), une réponse fixe.
private final class FallbackScriptedProvider: AIGenerating {
    private(set) var streamPrompts: [String] = []

    func generate(prompt: String) async throws -> String {
        guard prompt.contains("<user_query>") else { return "" }
        return """
        {"classification":{"skipSearch":false,"personalSearch":false,"academicSearch":false,\
        "discussionSearch":false,"showWeatherWidget":false,"showStockWidget":false,\
        "showCalculationWidget":false},"standaloneFollowUp":"population de la France"}
        """
    }

    func streamGenerate(prompt: String) -> AsyncThrowingStream<String, Error> {
        streamPrompts.append(prompt)
        return AsyncThrowingStream { continuation in
            continuation.yield("Environ 68 millions d'habitants.")
            continuation.finish()
        }
    }
}

private struct FallbackNoScrape: ScrapeServing {
    func scrape(url: String) async -> ScrapedPage {
        ScrapedPage(url: url, title: "", content: "", succeeded: false)
    }
}

private struct FallbackConstantSimilarity: TextSimilarityScoring {
    func similarities(of reference: String, against candidates: [String]) async -> [Double] {
        Array(repeating: 0.5, count: candidates.count)
    }
}

private struct FallbackNoDuplicate: TextSimilarityScoring {
    func similarities(of reference: String, against candidates: [String]) async -> [Double] {
        Array(repeating: 0, count: candidates.count)
    }
}

private struct FallbackNoLanguage: TextLanguageIdentifying {
    func dominantLanguage(of text: String) -> String? { nil }
}

/// Le moniteur ne dit PAS « hors connexion » (`resolveOfflinePlan` = `nil`), mais la recherche échoue
/// faute de réseau. `disconnectedPlan` : ce que le moteur ferait sans réseau (`nil` = non branché).
@MainActor
private final class FallbackHarness {
    let disconnectedPlan: OfflinePlan?
    let mode: ResponseMode
    let client: FailingSearXNGClient
    let chainError: (any Error & Sendable)?
    let provider = FallbackScriptedProvider()
    private(set) var orchestratorOfflineFlags: [Bool] = []

    /// - Parameter chainError: erreur de la source à clé de la chaîne ; `nil` = chaîne de l'app réduite à
    ///   SearXNG, sur le `FailoverManager` dont le client lève l'erreur réseau.
    init(
        disconnectedPlan: OfflinePlan?,
        mode: ResponseMode = .quick,
        client: FailingSearXNGClient = FailingSearXNGClient(),
        chainError: (any Error & Sendable)? = WebSearchError.noConnection
    ) {
        self.disconnectedPlan = disconnectedPlan
        self.mode = mode
        self.client = client
        self.chainError = chainError
    }

    func makeViewModel() -> ChatViewModel {
        let failoverManager = FailoverManager(client: client, instances: [URL(string: "https://searxng.example")!])
        let chain = if let chainError {
            WebSearchChain(
                keyedProviders: [ScriptedWebSearchProvider(kind: .tavily, outcome: .failure(chainError))],
                searxng: nil,
                openSourceProviders: { _ in [] }
            )
        } else {
            WebSearchChain(searxng: SearXNGWebSearchProvider(failover: failoverManager), openSourceProviders: { _ in [] })
        }
        return ChatViewModel(
            resolveProvider: { [self] in provider },
            resolveFailoverManager: { failoverManager },
            resolveWebSearchChain: { _ in chain },
            resolveOfflinePlan: { nil },
            resolveDisconnectedPlan: { [self] in disconnectedPlan },
            resolvePipelineConfiguration: { .cloud },
            readResponseMode: { [self] in mode },
            makeOrchestrator: { [self] inputs in
                orchestratorOfflineFlags.append(inputs.isOffline)
                return SearchOrchestrator(
                    failoverManager: inputs.failoverManager,
                    aiProvider: inputs.provider,
                    responseMode: inputs.responseMode,
                    configuration: inputs.configuration,
                    scrapeService: FallbackNoScrape(),
                    sourceRanker: SourceRanker(
                        relevanceScorer: FallbackConstantSimilarity(),
                        duplicateScorer: FallbackNoDuplicate(),
                        languageIdentifier: FallbackNoLanguage()
                    ),
                    widgets: [],
                    webSearchChain: inputs.webSearchChain,
                    isOffline: inputs.isOffline
                )
            },
            generateSuggestions: { _, _ in [] }
        )
    }
}

// MARK: - Repli dans le chat

@MainActor
@Suite("ChatViewModel — recherche sans réseau alors que le moniteur ne l'a pas encore vu (bug du 09/12)")
struct OfflineFallbackTests {
    private static let question = "Salut, quelle est la population de la France ?"

    @Test("Moteur local, chaîne de recherche « pas de connexion » : réponse sans recherche, sans erreur")
    func localEngineFallsBackAfterChainNoConnection() async throws {
        let harness = FallbackHarness(disconnectedPlan: .answerWithoutSearch)
        let viewModel = harness.makeViewModel()

        await viewModel.send(query: Self.question)

        let answer = try #require(viewModel.messages.last)
        #expect(answer.status == .completed)
        #expect(answer.text == "Environ 68 millions d'habitants.")
        #expect(answer.answeredOffline)
        #expect(answer.sources.isEmpty)
        #expect(viewModel.errorDescription == nil)
        #expect(viewModel.offlineNotice == nil)
        #expect(harness.orchestratorOfflineFlags == [false, true])
        #expect(harness.provider.streamPrompts.count == 1)
    }

    @Test("Moteur local, SearXNG dans la chaîne (URLError .notConnectedToInternet) : même repli")
    func localEngineFallsBackAfterSearXNGNoConnection() async throws {
        let harness = FallbackHarness(disconnectedPlan: .answerWithoutSearch, chainError: nil)
        let viewModel = harness.makeViewModel()

        await viewModel.send(query: Self.question)

        let answer = try #require(viewModel.messages.last)
        #expect(harness.client.callCount > 0)
        #expect(answer.status == .completed)
        #expect(answer.answeredOffline)
        #expect(viewModel.errorDescription == nil)
        #expect(harness.orchestratorOfflineFlags == [false, true])
    }

    @Test("Moteur cloud : comportement inchangé, l'erreur réseau est dite, aucune relance")
    func cloudEngineKeepsTheError() async throws {
        let harness = FallbackHarness(disconnectedPlan: .blocked(.cloudKey))
        let viewModel = harness.makeViewModel()

        await viewModel.send(query: Self.question)

        #expect(viewModel.errorDescription != nil)
        #expect(harness.orchestratorOfflineFlags == [false])
        #expect(harness.provider.streamPrompts.isEmpty)
        #expect(viewModel.messages.last?.status == .failed)
    }

    @Test("Erreur sans lien avec le réseau (limite de débit) : erreur ordinaire, aucune relance")
    func unrelatedErrorIsNotRetried() async throws {
        let harness = FallbackHarness(disconnectedPlan: .answerWithoutSearch, chainError: WebSearchError.rateLimited)
        let viewModel = harness.makeViewModel()

        await viewModel.send(query: Self.question)

        #expect(viewModel.errorDescription != nil)
        #expect(harness.orchestratorOfflineFlags == [false])
        #expect(viewModel.messages.last?.answeredOffline == false)
    }

    @Test("Mode Fiable + moteur local : jamais de réponse sans source, l'état « hors connexion » du Fiable")
    func reliableModeFallsBackToTheReliableNotice() async throws {
        let harness = FallbackHarness(disconnectedPlan: .answerWithoutSearch, mode: .reliable)
        let viewModel = harness.makeViewModel()

        await viewModel.send(query: Self.question)

        #expect(harness.provider.streamPrompts.isEmpty)
        #expect(viewModel.offlineNotice?.reason == .reliableMode)
        #expect(viewModel.errorDescription == nil)
        #expect(harness.orchestratorOfflineFlags == [false, true])
    }

    @Test("Moniteur déjà « hors connexion » : « Salut, … » ne cherche pas (la salutation ne change pas la route)")
    func greetingPlusQuestionOfflineDoesNotSearch() async throws {
        let client = FailingSearXNGClient()
        let provider = FallbackScriptedProvider()
        let failoverManager = FailoverManager(client: client, instances: [URL(string: "https://searxng.example")!])
        let viewModel = ChatViewModel(
            resolveProvider: { provider },
            resolveFailoverManager: { failoverManager },
            resolveOfflinePlan: { .answerWithoutSearch },
            resolvePipelineConfiguration: { .cloud },
            readResponseMode: { .quick },
            generateSuggestions: { _, _ in [] }
        )

        await viewModel.send(query: Self.question)

        let answer = try #require(viewModel.messages.last)
        #expect(client.callCount == 0)
        #expect(answer.status == .completed)
        #expect(answer.answeredOffline)
    }
}

// MARK: - Prédicat « l'appareil n'a pas de réseau »

@Suite("ChatViewModel.indicatesDeviceOffline — erreurs qui prouvent l'absence de réseau")
struct DeviceOfflineErrorTests {
    @Test("Erreurs « appareil sans réseau » reconnues", arguments: [
        URLError(.notConnectedToInternet) as any Error,
        URLError(.dataNotAllowed),
        WebSearchError.noConnection,
        FailoverExhaustedError(reasons: [], deviceOffline: true),
        WebSearchChainError.allSourcesFailed([
            WebSearchSourceFailure(source: .tavily, reason: .searchFailed(.noConnection)),
        ]),
    ])
    func recognized(error: any Error) {
        #expect(ChatViewModel.indicatesDeviceOffline(error))
    }

    @Test("Erreurs sans preuve d'absence de réseau ignorées", arguments: [
        URLError(.cannotFindHost) as any Error,
        URLError(.timedOut),
        WebSearchError.rateLimited,
        FailoverExhaustedError(reasons: [], deviceOffline: false),
        CancellationError(),
    ])
    func ignored(error: any Error) {
        #expect(!ChatViewModel.indicatesDeviceOffline(error))
    }
}
