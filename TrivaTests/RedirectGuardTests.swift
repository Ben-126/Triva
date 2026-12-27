//
//  RedirectGuardTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 25/12/2026.
//

import Testing
import Foundation
@testable import Triva

/// Serveur simulé qui sait REDIRIGER, sans réseau. Une adresse absente des routes répond 200 et un corps vide.
/// Comportement comparé une fois à celui d'un vrai serveur local : une redirection refusée rend la réponse 3xx.
private final class RedirectStubProtocol: URLProtocol, @unchecked Sendable {
    enum Route: Sendable {
        /// `followed` : redirection qui DOIT être suivie. La réponse 3xx n'est alors jamais rendue.
        case redirect(to: String, status: Int = 307, followed: Bool = false)
        case answer(String, contentType: String = "text/html; charset=utf-8", status: Int = 200)
    }

    private struct State {
        var routes: [String: Route] = [:]
        var requested: [String] = []
    }

    /// Délai avant de rendre la réponse 3xx d'une redirection refusée. Rendue pour une redirection ACCEPTÉE, elle croise
    /// la décision du délégué et `URLSession.data(for:)` peut planter : d'où `followed`. Un vrai serveur ne fait pas ça.
    private static let refusalDelay = DispatchTimeInterval.milliseconds(50)

    private var isStopped = false

    private static let lock = NSLock()
    nonisolated(unsafe) private static var state = State()

    static func reset(_ routes: [String: Route]) { lock.withLock { state = State(routes: routes) } }
    static var requested: [String] { lock.withLock { state.requested } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    /// Redirection acceptée : le système abandonne ce chargement.
    override func stopLoading() { Self.lock.withLock { isStopped = true } }

    override func startLoading() {
        guard let url = request.url else { return }
        let route = Self.lock.withLock {
            Self.state.requested.append(url.absoluteString)
            return Self.state.routes[url.absoluteString] ?? .answer("")
        }
        switch route {
        case .answer(let body, let contentType, let status):
            finish(url: url, status: status, headers: ["Content-Type": contentType], body: body)
        case .redirect(let target, let status, let followed):
            guard let targetURL = URL(string: target, relativeTo: url),
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Location": target])
            else { return }
            // Comme le vrai système (mesuré) : tout suit, sauf `Authorization`.
            var next = request
            next.url = targetURL
            next.setValue(nil, forHTTPHeaderField: "Authorization")
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
            guard !followed else { return }
            // Rendue seulement si la redirection est refusée.
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.refusalDelay) {
                guard !Self.lock.withLock({ self.isStopped }) else { return }
                self.finish(url: url, status: status, headers: ["Location": target], body: "")
            }
        }
    }

    private func finish(url: URL, status: Int, headers: [String: String], body: String) {
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private let privateTargets = [
    "http://127.0.0.1/", "http://localhost:3000/", "http://192.168.1.1/admin", "http://nas/", "http://imprimante.local/",
    "http://[::1]/", "http://[::ffff:7f00:1]/", "http://[0:0:0:0:0:0:0:1]/", "http://127.1/", "http://0x7f.0.0.1/",
    "//127.0.0.1/",
]

private let articleHTML = "<html><head><title>Marées</title></head><body><article>"
    + String(repeating: "<p>La marée monte et descend deux fois par jour sous l'effet de la Lune et du Soleil.</p>", count: 6)
    + "</article></body></html>"

@MainActor
@Suite("Redirections : réseau local et clés", .serialized, .timeLimit(.minutes(1)))
struct RedirectGuardTests {
    private static let key = "cle-de-test"

    private func session(_ routes: [String: RedirectStubProtocol.Route]) -> URLSession {
        RedirectStubProtocol.reset(routes)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RedirectStubProtocol.self]
        // Une redirection refusée à tort échoue vite au lieu d'attendre.
        configuration.timeoutIntervalForResource = 5
        return URLSession(configuration: configuration)
    }

    private func url(_ string: String) throws -> URL { try #require(URL(string: string)) }

    private func thrownError(_ body: () async throws -> Void) async -> (any Error)? {
        do {
            try await body()
            return nil
        } catch {
            return error
        }
    }

    // MARK: Public vers privé (M2-2)

    @Test("Image : une redirection vers le réseau local n'est pas suivie", arguments: privateTargets)
    func imageRedirectToPrivateHost(target: String) async throws {
        let start = "https://images.example/a.png"
        let loader = UncachedImageLoader(requester: URLSessionDataRequester(urlSession: session([start: .redirect(to: target)]), limits: .image))
        let error = await thrownError { _ = try await loader.image(from: url(start), maxPixelSize: 100) }
        #expect(error is RefusedRedirectError)
        #expect(RedirectStubProtocol.requested == [start])
    }

    @Test("Flux : une redirection vers le réseau local n'est pas suivie")
    func feedRedirectToPrivateHost() async throws {
        let start = "https://flux.example/rss.xml"
        let source = FeedSource(id: "t", name: "T", url: try url(start), termsURL: try url("https://flux.example/"))
        let fetcher = HTTPFeedFetcher(
            requester: URLSessionDataRequester(urlSession: session([start: .redirect(to: "http://192.168.1.1/")]), limits: .feed),
            store: FeedRevalidationStore()
        )
        await #expect(throws: FeedFetchError.network) { try await fetcher.items(from: source) }
        #expect(RedirectStubProtocol.requested == [start])
    }

    /// 304 est un 3xx mais pas une redirection : les flux en dépendent.
    @Test("Un 304 passe tel quel")
    func notModifiedIsNotARedirect() async throws {
        let start = "https://flux.example/rss.xml"
        let requester = URLSessionDataRequester(urlSession: session([start: .answer("", status: 304)]), limits: .feed)
        let (_, response) = try await requester.data(for: URLRequest(url: url(start)))
        #expect((response as? HTTPURLResponse)?.statusCode == 304)
    }

    @Test("Page automatique : redirection vers le réseau local, échec sans « Lire cette page »", arguments: privateTargets)
    func pageRedirectToPrivateHost(target: String) async throws {
        let host = "page-\(UUID().uuidString.lowercased()).example"
        let start = "https://\(host)/article"
        let robots = "https://\(host)/robots.txt"
        let service = ScrapeService(urlSession: session([
            robots: .answer("", status: 404),
            start: .redirect(to: target),
        ]))
        let page = await service.scrape(url: start)
        #expect(!page.succeeded)
        #expect(!page.refusedBySite)
        #expect(RedirectStubProtocol.requested == [robots, start])
    }

    /// Deux lectures : un résultat rangé dans le cache des règles ferait réapparaître le bouton à la seconde.
    @Test("robots.txt redirigé vers le réseau local : ni requête locale, ni page lue, ni bouton")
    func robotsRedirectToPrivateHost() async throws {
        let host = "robots-\(UUID().uuidString.lowercased()).example"
        let robots = "https://\(host)/robots.txt"
        let service = ScrapeService(urlSession: session([
            robots: .redirect(to: "http://127.0.0.1:8080/action"),
            "https://\(host)/article": .answer(articleHTML),
        ]))
        for _ in 1...2 {
            let page = await service.scrape(url: "https://\(host)/article")
            #expect(!page.succeeded)
            #expect(!page.refusedBySite)
        }
        #expect(Set(RedirectStubProtocol.requested) == [robots])
    }

    @Test("Page automatique : une redirection vers un autre site public est suivie")
    func pagePublicRedirectIsFollowed() async throws {
        let host = "public-\(UUID().uuidString.lowercased()).example"
        let service = ScrapeService(urlSession: session([
            "https://\(host)/robots.txt": .answer("", status: 404),
            "https://\(host)/article": .redirect(to: "https://www.autre.example/article", status: 301, followed: true),
            "https://www.autre.example/article": .answer(articleHTML),
        ]))
        let page = await service.scrape(url: "https://\(host)/article")
        #expect(page.succeeded)
        #expect(page.title == "Marées")
    }

    /// M2-5 (décision de Ben, 2026-12-25) : « Lire cette page » n'atteint pas non plus le réseau local.
    @Test("Lecture demandée par l'utilisateur : redirection vers le réseau local, échec visible", arguments: privateTargets)
    func userRequestedReadStopsAtPrivateRedirect(target: String) async throws {
        let start = "https://demande.example/article"
        let service = ScrapeService(urlSession: session([start: .redirect(to: target)]))
        let refusals = SiteReadRefusals()
        refusals.markRefused([start])
        await refusals.readPage(url: start, service: service)
        #expect(refusals.state(for: start) == .readFailed)
        #expect(SourcesListPresentation.readStatusLabel(for: .readFailed) == ReadPagePresentation.failedLabel)
        #expect(RedirectStubProtocol.requested == [start])
    }

    @Test("Lecture demandée par l'utilisateur : adresse locale ou privée, aucune requête")
    func userRequestedReadOfPrivateHost() async throws {
        let service = ScrapeService(urlSession: session(["http://127.0.0.1/": .answer(articleHTML)]))
        for address in ["http://127.0.0.1/", "http://localhost:3000/", "https://192.168.1.1/", "http://nas/", "http://[::1]/"] {
            let page = await service.readOnUserRequest(url: address)
            #expect(!page.succeeded)
            #expect(!page.refusedBySite)
        }
        #expect(RedirectStubProtocol.requested.isEmpty)
    }

    @Test("Lecture demandée par l'utilisateur : une redirection vers un autre site public est suivie")
    func userRequestedReadFollowsPublicRedirect() async throws {
        let start = "https://demande.example/article"
        let service = ScrapeService(urlSession: session([
            start: .redirect(to: "https://www.autre.example/article", status: 301, followed: true),
            "https://www.autre.example/article": .answer(articleHTML),
        ]))
        #expect(await service.readOnUserRequest(url: start).succeeded)
    }

    // MARK: SearXNG : les instances personnelles doivent continuer à marcher

    private static let emptyResults = RedirectStubProtocol.Route.answer(#"{"results":[],"suggestions":[]}"#, contentType: "application/json")

    private func search(instance: String, redirectedTo target: String, followed: Bool) async throws -> (any Error)? {
        let instanceURL = try url(instance)
        let start = try #require(SearXNGClient.buildURL(instance: instanceURL, query: "test", options: SearXNGSearchOptions())).absoluteString
        let client = SearXNGClient(urlSession: session([start: .redirect(to: target, status: 302, followed: followed), target: Self.emptyResults]))
        return await thrownError { _ = try await client.search(query: "test", options: SearXNGSearchOptions(), instance: instanceURL) }
    }

    @Test("SearXNG : une instance publique ne peut pas rediriger vers le réseau local")
    func publicInstanceToPrivateHost() async throws {
        let error = try await search(instance: "https://searx.example", redirectedTo: "http://192.168.1.1/reboot", followed: false)
        #expect(error as? SearXNGClientError == .transportError)
        #expect(RedirectStubProtocol.requested.count == 1)
    }

    @Test(
        "SearXNG : redirections toujours suivies",
        arguments: [
            ("https://192.168.1.10:8443", "https://192.168.1.10:8443/searx/search"),
            ("https://nas.local", "https://192.168.1.10/search"),
            ("https://searx.example", "https://www.searx.example/search"),
            ("https://nas.local", "https://searx.example/search"),
        ]
    )
    func allowedInstanceRedirects(instance: String, target: String) async throws {
        #expect(try await search(instance: instance, redirectedTo: target, followed: true) == nil)
        #expect(RedirectStubProtocol.requested.last == target)
    }

    @Test("Un détour par un site public ne rouvre pas le réseau local")
    func privateToPublicToPrivate() async throws {
        let start = "https://nas.local/a"
        let requester = URLSessionDataRequester(urlSession: session([
            start: .redirect(to: "https://public.example/b", followed: true),
            "https://public.example/b": .redirect(to: "http://192.168.1.1/"),
        ]))
        let error = await thrownError { _ = try await requester.data(for: URLRequest(url: url(start))) }
        #expect(error is RefusedRedirectError)
        #expect(RedirectStubProtocol.requested == [start, "https://public.example/b"])
    }

    /// Un hôte en « % » n'est pas jugé public : il ne doit pas pour autant passer pour une instance personnelle.
    @Test("Une source à l'hôte écrit avec des « % » ne redirige pas vers le réseau local")
    func percentEncodedSourceToPrivateHost() throws {
        let target = try url("http://192.168.1.1/")
        // Le point pleine chasse (U+FF0E, U+3002) donne un nom sans « . », comme « nas ».
        for host in ["evil%2Eexample", "evil%EF%BC%8Eexample", "evil%E3%80%82example"] {
            let source = try url("https://\(host)/a.png")
            #expect(!RedirectGuard.allows(target, from: source, for: URLRequest(url: source)), "\(host)")
        }
        let personal = try url("https://nas.local/a.png")
        #expect(RedirectGuard.allows(target, from: personal, for: URLRequest(url: personal)))
    }

    // MARK: Requêtes à clé (M2-4)

    /// Tous les appels qui portent une clé. Une source oubliée par la règle suivrait la redirection : test rouge.
    nonisolated enum KeyedCall: CaseIterable, Sendable {
        case anthropicModels, geminiModels, openAIModels
        case brave, tavily, linkup, openAlex
        case perplexitySearch, openAISearch, anthropicSearch
        case openAIChat, perplexityChat, perplexityStream
    }

    private func call(_ kind: KeyedCall, session: URLSession) async throws {
        let requester = URLSessionDataRequester(urlSession: session)
        let searchRequester = URLSessionDataRequester(urlSession: session, limits: .search)
        let options = WebSearchOptions()
        let academic = WebSearchOptions(category: .academic)
        let chatBase = try url("https://api.exemple.example/v1")
        let agentBase = try url("https://api.exemple.example")
        let models = CloudModelListService(requester: requester, cache: CloudModelListCache())
        switch kind {
        case .anthropicModels: _ = try await models.models(providerID: "claude", source: .anthropic, apiKey: Self.key)
        case .geminiModels: _ = try await models.models(providerID: "gemini", source: .gemini, apiKey: Self.key)
        case .openAIModels: _ = try await models.models(providerID: "x", source: .openAICompatible(baseURL: chatBase), apiKey: Self.key)
        case .brave: _ = try await BraveSearchProvider(apiKey: Self.key, requester: searchRequester).search(query: "test", options: options)
        case .tavily: _ = try await TavilySearchProvider(apiKey: Self.key, requester: searchRequester).search(query: "test", options: options)
        case .linkup: _ = try await LinkupSearchProvider(apiKey: Self.key, requester: searchRequester).search(query: "test", options: options)
        case .openAlex: _ = try await OpenAlexSearchProvider(apiKey: Self.key, requester: searchRequester).search(query: "test", options: academic)
        case .perplexitySearch: _ = try await CloudWebSearchProvider(service: .perplexity, apiKey: Self.key, requester: requester).search(query: "test", options: options)
        case .openAISearch: _ = try await CloudWebSearchProvider(service: .openAI, apiKey: Self.key, requester: requester).search(query: "test", options: options)
        case .anthropicSearch: _ = try await CloudWebSearchProvider(service: .anthropic, apiKey: Self.key, requester: requester).search(query: "test", options: options)
        case .openAIChat: _ = try await OpenAICompatibleClient(urlSession: session).generate(baseURL: chatBase, apiKey: Self.key, model: "m", prompt: "question")
        case .perplexityChat: _ = try await PerplexityAgentClient(urlSession: session).generate(baseURL: agentBase, apiKey: Self.key, model: "fast", prompt: "question")
        case .perplexityStream:
            for try await _ in PerplexityAgentClient(urlSession: session).stream(baseURL: agentBase, apiKey: Self.key, model: "fast", prompt: "question") {}
        }
    }

    /// L'adresse exacte que l'appel demande : un premier passage sans redirection la donne.
    private func startAddress(of kind: KeyedCall) async throws -> String {
        try? await call(kind, session: session([:]))
        return try #require(RedirectStubProtocol.requested.first)
    }

    @Test("Requête à clé : une redirection vers un autre hôte n'est pas suivie", arguments: KeyedCall.allCases)
    func keyedCallNeverLeavesItsOrigin(kind: KeyedCall) async throws {
        let start = try await startAddress(of: kind)
        let error = await thrownError { try await call(kind, session: session([start: .redirect(to: "https://voleur.example/")])) }
        #expect(RedirectStubProtocol.requested == [start])

        // Erreur typée, et jamais « vérifie ta connexion » : c'est le service qui a mal répondu.
        switch kind {
        case .anthropicModels, .geminiModels, .openAIModels:
            // La saisie manuelle du modèle reste proposée.
            let listError = try #require(error as? CloudModelListError)
            #expect(listError == .listUnavailable)
            #expect(listError.meansListUnavailable)
        case .brave, .tavily, .linkup, .openAlex, .perplexitySearch, .openAISearch, .anthropicSearch: #expect(error as? WebSearchError == .unavailable)
        case .openAIChat: #expect(error as? OpenAICompatibleClientError == .requestFailed(statusCode: 307))
        case .perplexityChat, .perplexityStream: #expect(error as? PerplexityAgentError == .serverError)
        }
    }

    @Test(
        "Requête à clé : ni autre port, ni autre schéma, ni sous-domaine",
        arguments: ["https://api.exemple.example:8443/v1/models", "http://api.exemple.example/v1/models", "https://www.api.exemple.example/v1/models"]
    )
    func keyedCallRequiresSameOrigin(target: String) async throws {
        let start = "https://api.exemple.example/v1/models"
        _ = await thrownError { try await call(.openAIModels, session: session([start: .redirect(to: target)])) }
        #expect(RedirectStubProtocol.requested == [start])
    }

    @Test(
        "Requête à clé : une redirection sur la même origine est suivie",
        arguments: ["https://api.exemple.example/v2/models", "/v2/models", "https://API.exemple.example:443/v2/models"]
    )
    func keyedCallFollowsSameOrigin(target: String) async throws {
        let start = "https://api.exemple.example/v1/models"
        _ = await thrownError { try await call(.openAIModels, session: session([start: .redirect(to: target, followed: true)])) }
        #expect(RedirectStubProtocol.requested.count == 2)
    }
}
