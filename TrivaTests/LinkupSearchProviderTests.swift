//
//  LinkupSearchProviderTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 27/12/2026.
//

import Testing
import Foundation
@testable import Triva

@Suite("LinkupSearchProvider")
struct LinkupSearchProviderTests {
    private static let secret = "linkup-secret-key-9012"

    /// Format documenté de `outputType: "searchResults"`.
    private static let fixture = """
    {
      "results": [
        {
          "type": "text",
          "name": "Swift Concurrency Documentation",
          "url": "https://www.swift.org/documentation/concurrency/",
          "content": "Swift's concurrency model is built on   structured\\nconcurrency.",
          "favicon": "https://www.swift.org/favicon.ico",
          "publishedAt": "2026-07-30"
        },
        { "type": "text", "name": "", "url": "https://developer.apple.com/news/", "content": "", "favicon": "" },
        { "type": "image", "name": "Schéma", "url": "https://exemple.fr/image.png" },
        { "type": "text", "name": "ignoré", "url": "ftp://exemple.fr/fichier", "content": "ignoré", "favicon": "" }
      ]
    }
    """

    private static func failure(_ code: String, status: Int) -> String {
        #"{"error":{"code":"\#(code)","details":[],"message":"x"},"statusCode":\#(status)}"#
    }

    private func provider(
        status: Int = 200,
        body: String = LinkupSearchProviderTests.fixture
    ) -> (LinkupSearchProvider, BYOKTestRequester) {
        let requester = BYOKTestRequester(status: status, body: body)
        return (LinkupSearchProvider(apiKey: Self.secret, requester: requester), requester)
    }

    private func jsonBody(of request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("décode name / url / content, ignore les images et les liens non http(s)")
    func decodesFixture() async throws {
        let (provider, _) = provider()
        let response = try await provider.search(query: "swift concurrency", options: WebSearchOptions())

        #expect(response.results.count == 2)
        #expect(response.results[0].title == "Swift Concurrency Documentation")
        #expect(response.results[0].content == "Swift's concurrency model is built on structured concurrency.")
        #expect(response.results[1].title == "developer.apple.com")
        #expect(response.results[1].content == nil)
        #expect(provider.kind == .linkup)
    }

    @Test("extraits transitoires : jamais écrits dans l'historique ni les favoris")
    func excerptsAreTransient() async throws {
        let (provider, _) = provider()
        let result = try #require(try await provider.search(query: "x", options: WebSearchOptions()).results.first)
        #expect(result.content != nil)
        #expect(result.excerptIsTransient)
        #expect(result.persistedExcerpt == nil)
    }

    @Test("un extrait démesuré est coupé à la borne de Triva")
    func clipsLongExcerpts() throws {
        let long = String(repeating: "mot ", count: 5_000)
        let data = Data(#"{"results":[{"type":"text","name":"T","url":"https://t.example","content":"\#(long)"}]}"#.utf8)
        let content = try #require(try LinkupSearchProvider.parse(data, maxResults: 5).results.first?.content)
        #expect(content.count <= SearXNGTextLimits.excerpt + 1)
    }

    @Test("requête : POST, Bearer, profondeur fast, résultats bruts, aucune clé dans l'URL")
    func buildsRequest() throws {
        let (provider, _) = provider()
        let request = try provider.buildRequest(query: "  swift  ", options: WebSearchOptions(language: "fr-FR", maxResults: 6))

        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://api.linkup.so/v1/search")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.secret)")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let body = try jsonBody(of: request)
        #expect(body["q"] as? String == "swift")
        #expect(body["depth"] as? String == "fast")
        #expect(body["outputType"] as? String == "searchResults")
        #expect(body["maxResults"] as? Int == 6)
        #expect(body["maxTokensPerSnippet"] as? Int == LinkupSearchProvider.maxTokensPerSnippet)
        #expect(body["includeImages"] as? Bool == false)
        // Rien d'autre : l'API n'a ni langue ni filtre adulte.
        #expect(body.count == 6)
    }

    @Test("maxResults est borné à 1...20", arguments: [(0, 1), (-3, 1), (12, 12), (20, 20), (50, 20)])
    func clampsMaxResults(requested: Int, expected: Int) throws {
        let (provider, _) = provider()
        let body = try jsonBody(of: provider.buildRequest(query: "x", options: WebSearchOptions(maxResults: requested)))
        #expect(body["maxResults"] as? Int == expected)
    }

    @Test("400 « aucun résultat » : réponse vide, pas une erreur, et la clé reste valide")
    func noResultIsNotAFailure() async throws {
        let (provider, _) = provider(status: 400, body: Self.failure("SEARCH_QUERY_NO_RESULT", status: 400))
        #expect(try await provider.search(query: "zzz", options: WebSearchOptions()).results.isEmpty)
        #expect(try await provider.validateKey() == .valid)
    }

    @Test("statut HTTP -> WebSearchError (429 = débit ou crédit épuisé)", arguments: [
        (401, WebSearchError.unauthorized), (402, .unauthorized), (403, .unauthorized), (429, .rateLimited),
        (500, .unavailable), (504, .unavailable), (400, .invalidResponse),
    ])
    func mapsStatus(status: Int, expected: WebSearchError) async {
        let (provider, _) = provider(status: status, body: Self.failure("VALIDATION_ERROR", status: status))
        let error = await byokThrownError { _ = try await provider.search(query: "x", options: WebSearchOptions()) }
        #expect(error as? WebSearchError == expected)
    }

    @Test("le code « aucun résultat » ne compte que sur un 400, et un corps illisible reste une erreur")
    func noResultCodeNeedsA400() async {
        for (status, body) in [(401, Self.failure("SEARCH_QUERY_NO_RESULT", status: 401)), (400, "<html>")] {
            let (provider, _) = provider(status: status, body: body)
            let error = await byokThrownError { _ = try await provider.search(query: "x", options: WebSearchOptions()) }
            #expect(error is WebSearchError)
        }
    }

    @Test("clé vide : missingKey, aucune requête ; requête vide : aucune requête")
    func guards() async throws {
        let requester = BYOKTestRequester(body: Self.fixture)
        let noKey = LinkupSearchProvider(apiKey: " ", requester: requester)
        let error = await byokThrownError { _ = try await noKey.search(query: "x", options: WebSearchOptions()) }
        #expect(error as? WebSearchError == .missingKey)

        let withKey = LinkupSearchProvider(apiKey: Self.secret, requester: requester)
        #expect(try await withKey.search(query: " ", options: WebSearchOptions()).results.isEmpty)
        #expect(requester.requests.isEmpty)
    }

    @Test("la clé n'apparaît dans aucune erreur ni description")
    func keyNeverLeaks() async {
        let leaky = URL(string: "https://api.linkup.so/v1/search?key=\(Self.secret)")
        let requester = BYOKTestRequester { _ in
            throw URLError(.secureConnectionFailed, userInfo: [NSURLErrorFailingURLErrorKey: leaky as Any])
        }
        let provider = LinkupSearchProvider(apiKey: Self.secret, requester: requester)
        let error = await byokThrownError { _ = try await provider.search(query: "x", options: WebSearchOptions()) }

        #expect(error as? WebSearchError == .unavailable)
        #expect(String(reflecting: error as Any).contains(Self.secret) == false)
        #expect(String(reflecting: provider).contains(Self.secret) == false)
        // Fournisseur neuf : le faux transport du premier garde sa requête, en-tête compris.
        var output = ""
        dump(self.provider().0, to: &output)
        #expect(output.contains(Self.secret) == false)
    }

    @Test("annulation propagée telle quelle")
    func cancellation() async {
        let provider = LinkupSearchProvider(apiKey: Self.secret, requester: BYOKTestRequester { _ in throw CancellationError() })
        let error = await byokThrownError { _ = try await provider.search(query: "x", options: WebSearchOptions()) }
        #expect(error is CancellationError)
    }

    @Test("validateKey : valide, crédit épuisé, refusée")
    func validation() async throws {
        #expect(try await provider().0.validateKey() == .valid)
        #expect(try await provider(status: 429, body: "{}").0.validateKey() == .validQuotaReached)
        let refused = provider(status: 401, body: "{}").0
        let error = await byokThrownError { _ = try await refused.validateKey() }
        #expect(error as? WebSearchError == .unauthorized)
    }
}
