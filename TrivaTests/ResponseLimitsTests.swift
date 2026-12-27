//
//  ResponseLimitsTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 25/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// Serveur simulé qui envoie son corps PAR MORCEAUX, sans réseau. Le corps est toujours fini : un code sans borne le lit
/// en entier et le test échoue au lieu de bloquer.
private final class ChunkedStubProtocol: URLProtocol, @unchecked Sendable {
    struct Script: Sendable {
        var chunks: [Data] = []
        var pause: TimeInterval = 0
        /// Coupure du réseau après le dernier morceau.
        var breaksAtEnd = false
        var status = 200
        var headers: [String: String] = [:]
    }

    /// Un objet par test : le fil d'envoi d'un test fini ne peut pas écrire dans l'état du suivant.
    private final class Run: @unchecked Sendable {
        let script: Script
        var sentEverything = false
        var acceptEncoding: String?
        init(script: Script) { self.script = script }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var run = Run(script: Script())

    private var isStopped = false

    static func reset(_ script: Script) { lock.withLock { run = Run(script: script) } }
    static var sentEverything: Bool { lock.withLock { run.sentEverything } }
    static var acceptEncoding: String? { lock.withLock { run.acceptEncoding } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { Self.lock.withLock { isStopped = true } }

    override func startLoading() {
        let run = Self.lock.withLock {
            Self.run.acceptEncoding = request.value(forHTTPHeaderField: "Accept-Encoding")
            return Self.run
        }
        let script = run.script
        let response = HTTPURLResponse(url: request.url!, statusCode: script.status, httpVersion: "HTTP/1.1", headerFields: script.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        Thread.detachNewThread { [self] in
            for chunk in script.chunks {
                if script.pause > 0 { Thread.sleep(forTimeInterval: script.pause) }
                if Self.lock.withLock({ isStopped }) { return }
                client?.urlProtocol(self, didLoad: chunk)
            }
            if script.breaksAtEnd {
                client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            } else {
                Self.lock.withLock { run.sentEverything = true }
                client?.urlProtocolDidFinishLoading(self)
            }
        }
    }
}

@MainActor
@Suite("Réponses bornées : taille, durée, extraits", .serialized, .timeLimit(.minutes(1)))
struct ResponseLimitsTests {
    private let address = URL(string: "https://serveur.example/a")!
    private static let emptyResults = Data(#"{"results":[],"suggestions":[]}"#.utf8)

    private func session(_ script: ChunkedStubProtocol.Script, maxDuration: TimeInterval = 30) -> URLSession {
        ChunkedStubProtocol.reset(script)
        let configuration = ResponseLimits(maxBytes: 0, maxDuration: maxDuration).makeConfiguration()
        configuration.protocolClasses = [ChunkedStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// `limits` de production, serveur simulé.
    private func requester(_ script: ChunkedStubProtocol.Script, limits: ResponseLimits) -> URLSessionDataRequester {
        URLSessionDataRequester(urlSession: session(script, maxDuration: limits.maxDuration), limits: limits)
    }

    /// 40 morceaux de 64 Ko, espacés : du JSON valide (espaces puis objet), donc accepté par un code sans borne.
    private static let oversized = ChunkedStubProtocol.Script(
        chunks: Array(repeating: Data(repeating: 0x20, count: 65_536), count: 40) + [emptyResults], pause: 0.005
    )

    // MARK: Taille

    @Test("Au-delà du plafond : erreur typée et chargement arrêté")
    func oversizedBodyIsRefused() async {
        let limits = ResponseLimits(maxBytes: 200_000, maxDuration: 30)
        let requester = requester(Self.oversized, limits: limits)
        await #expect(throws: ResponseTooLargeError.self) { _ = try await requester.data(for: URLRequest(url: address)) }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(!ChunkedStubProtocol.sentEverything)
    }

    @Test("Le plafond exact passe, un octet de plus non", arguments: [(200_000, true), (200_001, false)])
    func limitIsInclusive(size: Int, accepted: Bool) async throws {
        let body = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let limits = ResponseLimits(maxBytes: 200_000, maxDuration: 30)
        let requester = requester(.init(chunks: [body.prefix(70_000), body.dropFirst(70_000)]), limits: limits)
        if accepted {
            let (data, _) = try await requester.data(for: URLRequest(url: address))
            #expect(data == body)
        } else {
            await #expect(throws: ResponseTooLargeError.self) { _ = try await requester.data(for: URLRequest(url: address)) }
        }
    }

    @Test("SearXNG : une réponse démesurée est imputée à l'instance")
    func oversizedSearch() async {
        let client = SearXNGClient(urlSession: session(Self.oversized), limits: ResponseLimits(maxBytes: 200_000, maxDuration: 30))
        await #expect(throws: SearXNGClientError.decodingFailed) {
            _ = try await client.search(query: "test", options: SearXNGSearchOptions(), instance: address)
        }
    }

    @Test("Flux démesuré : tooLarge")
    func oversizedFeed() async {
        let limits = ResponseLimits(maxBytes: 200_000, maxDuration: 30)
        let source = FeedSource(id: "t", name: "T", url: address, termsURL: address)
        let fetcher = HTTPFeedFetcher(requester: requester(Self.oversized, limits: limits), store: FeedRevalidationStore())
        await #expect(throws: FeedFetchError.tooLarge) { _ = try await fetcher.items(from: source) }
    }

    @Test("Annuaire démesuré : format invalide, pas « réseau » (nouvel essai dans 24 h, pas 1 h)")
    func oversizedDirectory() async {
        let store = SearXNGDirectoryStore()
        let now = Date(timeIntervalSince1970: 1_793_000_000)
        let refresher = SearXNGDirectoryRefresher(
            requester: requester(Self.oversized, limits: ResponseLimits(maxBytes: 200_000, maxDuration: 30)), prober: nil, store: store
        )
        #expect(await refresher.refreshIfNeeded(now: now) == .failed(.invalidFormat))
        #expect(!ChunkedStubProtocol.sentEverything)
        #expect(store.load().nextAttemptAt == now.addingTimeInterval(SearXNGDirectoryRefresher.refreshInterval))
    }

    @Test("Image démesurée : refusée avant tout décodage")
    func oversizedImage() async {
        let loader = UncachedImageLoader(requester: requester(Self.oversized, limits: ResponseLimits(maxBytes: 200_000, maxDuration: 30)))
        await #expect(throws: ResponseTooLargeError.self) { _ = try await loader.image(from: address, maxPixelSize: 100) }
    }

    @Test("Source de recherche démesurée : réponse invalide")
    func oversizedOpenSource() async {
        let provider = WikipediaSearchProvider(requester: requester(Self.oversized, limits: ResponseLimits(maxBytes: 200_000, maxDuration: 30)))
        await #expect(throws: WebSearchError.invalidResponse) {
            _ = try await provider.search(query: "test", options: WebSearchOptions())
        }
        #expect(!ChunkedStubProtocol.sentEverything)
    }

    /// Le système décompresse avant que le plafond agisse : une image compressée est refusée sur ses en-têtes.
    @Test("Image : corps non compressé demandé, réponse compressée refusée", arguments: ["gzip", "br", "identity"])
    func compressedImageIsRefused(encoding: String) async throws {
        let script = ChunkedStubProtocol.Script(chunks: [Data("petit".utf8)], headers: ["Content-Encoding": encoding])
        let requester = requester(script, limits: .image)
        let request = UncachedImageLoader.request(for: address)
        if encoding == "identity" {
            #expect(try await requester.data(for: request).0 == Data("petit".utf8))
        } else {
            await #expect(throws: ResponseTooLargeError.self) { _ = try await requester.data(for: request) }
        }
        #expect(ChunkedStubProtocol.acceptEncoding == "identity")
    }

    /// Du JSON ou du XML non compressé pèserait plusieurs fois plus lourd sur le réseau.
    @Test("Recherche, annuaire, flux : compression laissée au système", arguments: [ResponseLimits.search, .directory, .feed])
    func otherUsesKeepCompression(limits: ResponseLimits) async throws {
        let script = ChunkedStubProtocol.Script(chunks: [Data("petit".utf8)], headers: ["Content-Encoding": "identity"])
        _ = try await requester(script, limits: limits).data(for: URLRequest(url: address))
        #expect(ChunkedStubProtocol.acceptEncoding != "identity")
        #expect(!limits.refusesCompression)
    }

    // MARK: Durée et coupures

    @Test("Un octet de temps en temps : la recherche s'arrête à la durée totale")
    func drippingServerTimesOut() async {
        let drip = ChunkedStubProtocol.Script(chunks: Array(repeating: Data([0x20]), count: 30) + [Self.emptyResults], pause: 0.1)
        let client = SearXNGClient(urlSession: session(drip, maxDuration: 1))
        await #expect(throws: SearXNGClientError.timeout) {
            _ = try await client.search(query: "test", options: SearXNGSearchOptions(), instance: address)
        }
        #expect(!ChunkedStubProtocol.sentEverything)
    }

    @Test("Coupure au milieu du corps : erreur, jamais un corps incomplet")
    func brokenBodyIsAnError() async {
        let script = ChunkedStubProtocol.Script(chunks: [Data(repeating: 0x20, count: 1_000)], breaksAtEnd: true)
        let requester = requester(script, limits: .search)
        await #expect(throws: URLError.self) { _ = try await requester.data(for: URLRequest(url: address)) }
    }

    @Test("Annulation pendant la lecture : jamais une réponse")
    func cancellationStopsReading() async {
        let drip = ChunkedStubProtocol.Script(chunks: Array(repeating: Data([0x20]), count: 30) + [Self.emptyResults], pause: 0.1)
        let requester = requester(drip, limits: .search)
        let request = URLRequest(url: address)
        let task = Task { try await requester.data(for: request) }
        try? await Task.sleep(for: .milliseconds(400))
        task.cancel()
        let result = await task.result
        #expect(throws: (any Error).self) { try result.get() }
        #expect(!ChunkedStubProtocol.sentEverything)
    }

    /// Les aperçus de l'app chargent des images `data:`.
    @Test("Une adresse data: se lit toujours par la voie des images")
    func dataURLStillWorks() async throws {
        let url = try #require(URL(string: "data:text/plain;base64,VHJpdmE="))
        let (data, _) = try await URLSessionDataRequester.image.data(for: UncachedImageLoader.request(for: url))
        #expect(data == Data("Triva".utf8))
    }

    // MARK: Bornes de production

    @Test("Chaque usage a sa session : sans cache, durée totale bornée")
    func productionSessions() {
        let requesters: [(URLSessionDataRequester, ResponseLimits)] = [
            (.search, .search), (.directory, .directory), (.feed, .feed), (.image, .image),
        ]
        for (requester, limits) in requesters {
            #expect(requester.limits == limits)
            #expect(requester.urlSession.configuration.timeoutIntervalForResource == limits.maxDuration)
            #expect(requester.urlSession.configuration.urlCache == nil)
        }
        #expect(SearXNGClient().urlSession === URLSessionDataRequester.search.urlSession)
    }

    @Test("IA cloud : ni plafond ni durée totale, une longue réponse n'est pas coupée")
    func cloudSessionIsUnchanged() {
        let system = URLSessionConfiguration.ephemeral.timeoutIntervalForResource
        #expect(URLSessionDataRequester.uncachedSession.configuration.timeoutIntervalForResource == system)
        #expect(URLSessionDataRequester().limits == nil)
        #expect(OpenAICompatibleClient().urlSession === URLSessionDataRequester.uncachedSession)
        #expect(PerplexityAgentClient().urlSession === URLSessionDataRequester.uncachedSession)
    }

    private func defaultRequester(of value: Any, path: [String] = ["requester"]) throws -> URLSessionDataRequester {
        var current = value
        for label in path {
            current = try #require(Mirror(reflecting: current).children.first { $0.label == label }?.value)
        }
        return try #require(current as? URLSessionDataRequester)
    }

    @Test("Construit par défaut, chaque service prend les bornes de son usage")
    func defaultWiring() throws {
        let searches: [Any] = [
            WikipediaSearchProvider(), MarginaliaSearchProvider(), ArXivSearchProvider(), OpenAlexSearchProvider(),
            BraveSearchProvider(apiKey: "cle-de-test"), TavilySearchProvider(apiKey: "cle-de-test"),
            LinkupSearchProvider(apiKey: "cle-de-test"), OpenSourceSearchChain(),
        ]
        for service in searches {
            #expect(try defaultRequester(of: service).limits == .search, "\(type(of: service))")
        }
        #expect(try defaultRequester(of: SearXNGDirectoryRefresher(store: SearXNGDirectoryStore())).limits == .directory)
        #expect(try defaultRequester(of: HTTPFeedFetcher()).limits == .feed)
        #expect(try defaultRequester(of: UncachedImageLoader()).limits == .image)
        #expect(try defaultRequester(of: CloudModelListService()).limits == nil)
        #expect(try defaultRequester(of: CloudWebSearchProvider(service: .openAI, apiKey: "cle-de-test")).limits == nil)
    }

    // MARK: Textes d'un résultat SearXNG

    private func search(results: [[String: Any]]) async throws -> SearXNGSearchResponse {
        let body = try JSONSerialization.data(withJSONObject: ["results": results, "suggestions": ["marée"]])
        let client = SearXNGClient(urlSession: session(.init(chunks: [body])))
        return try await client.search(query: "test", options: SearXNGSearchOptions(), instance: address)
    }

    @Test("Titre et extrait démesurés : coupés à 300 et 1 000 caractères")
    func longTextsAreClipped() async throws {
        let response = try await search(results: [[
            "title": String(repeating: "t", count: 50_000), "url": "https://a.example/", "content": String(repeating: "é", count: 100_000),
            "author": String(repeating: "a", count: 50_000), "img_src": "https://a.example/" + String(repeating: "i", count: 50_000),
        ]])
        let result = try #require(response.results.first)
        #expect(result.title == String(repeating: "t", count: 300))
        #expect(result.content == String(repeating: "é", count: 1_000))
        #expect(result.author?.count == 300)
        #expect(result.imgSrc == nil)
    }

    @Test("Un « caractère » de 100 000 marques combinantes ne passe pas le plafond en scalaires")
    func combiningMarksAreBounded() async throws {
        let marks = String(repeating: "\u{0301}", count: 100_000)
        let response = try await search(results: [["title": "Titre a" + marks, "url": "https://a.example/", "content": "Extrait a" + marks]])
        let result = try #require(response.results.first)
        #expect(result.title.unicodeScalars.count <= 1_200)
        #expect((result.content ?? "").unicodeScalars.count <= 4_000)
        #expect(result.title.hasPrefix("Titre"))
    }

    /// Une adresse coupée serait une AUTRE adresse : le résultat est écarté.
    @Test("Adresse de plus de 2 000 caractères : résultat écarté, les autres restent dans l'ordre")
    func longAddressIsDropped() async throws {
        let base = "https://a.example/"
        let longest = base + String(repeating: "x", count: 2_000 - base.count)
        let response = try await search(results: [
            ["title": "Un", "url": longest], ["title": "Deux", "url": longest + "x"], ["title": "Trois", "url": "https://b.example/"],
        ])
        #expect(response.results.map(\.url) == [longest, "https://b.example/"])
    }

    @Test("Un résultat ordinaire reste intact")
    func ordinaryResultIsUntouched() async throws {
        let response = try await search(results: [[
            "title": "Marées 🌊", "url": "https://a.example/é?q=1", "content": "Deux fois par jour.", "author": "Ana",
            "img_src": "https://a.example/i.png", "thumbnail_src": "https://a.example/s.png", "thumbnail": "https://a.example/t.png",
            "iframe_src": "https://a.example/v",
        ]])
        #expect(response.results == [SearXNGSearchResult(
            title: "Marées 🌊", url: "https://a.example/é?q=1", content: "Deux fois par jour.", imgSrc: "https://a.example/i.png",
            thumbnailSrc: "https://a.example/s.png", thumbnail: "https://a.example/t.png", author: "Ana", iframeSrc: "https://a.example/v"
        )])
        #expect(response.suggestions == ["marée"])
    }

    @Test("Planner : titre coupé à 300 caractères, adresse entière")
    func plannerTitleIsClipped() {
        let url = "https://a.example/" + String(repeating: "x", count: 500)
        let source = SearXNGSearchResult(
            title: String(repeating: "t", count: 50_000), url: url, content: nil, imgSrc: nil, thumbnailSrc: nil, thumbnail: nil,
            author: nil, iframeSrc: nil
        )
        let prompt = SearchOrchestrator.plannerPrompt(
            query: "q", displayedSources: [source], availableActionNames: ["scrapeURL", "done"], iteration: 2, maxIterations: 3
        )
        #expect(prompt.contains("1. " + String(repeating: "t", count: 300) + " — " + url))
    }
}
