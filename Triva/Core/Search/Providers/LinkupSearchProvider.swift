//
//  LinkupSearchProvider.swift
//  Triva
//
//  Created by ben podrojsky on 27/12/2026.
//

import Foundation

/// Source de recherche Linkup (clé personnelle de l'utilisateur, BYOK).
///
/// Sources officielles (consultées le 2026-12-27) :
/// - https://docs.linkup.so/pages/documentation/endpoints/search/overview
/// - https://docs.linkup.so/pages/documentation/platform/errors
/// - https://www.linkup.so/terms-of-use (conditions d'août 2025)
///
/// Requête : `POST https://api.linkup.so/v1/search`, en-tête `Authorization: Bearer …`, corps
/// JSON `{ q, depth, outputType, maxResults, maxTokensPerSnippet, includeImages }`.
///
/// Choix de paramètres :
/// - `depth = "fast"` : environ 1 s, au même prix que « standard ». « deep » coûte dix fois plus
///   et prend 5 à 30 s, au-delà du délai de Triva. « standard » et « deep » font aussi lire la
///   requête par une IA qui en suit les instructions ; « fast » la passe telle quelle à l'index ;
/// - `outputType = "searchResults"` : Triva fait sa propre synthèse et ses propres citations ;
/// - `maxResults` borné à 1…20 (bornes documentées ; le prix n'en dépend pas) ;
/// - `maxTokensPerSnippet` : les extraits de Linkup peuvent être longs, et la borne n'est qu'un
///   « meilleur effort » de leur côté. `SearXNGSearchResult.bounded` la garantit du nôtre ;
/// - ni langue ni filtre adulte : l'API n'offre pas ces réglages (voir `SafeSearchPolicy`).
///
/// AUCUN RÉSULTAT : Linkup répond alors 400, code `SEARCH_QUERY_NO_RESULT`, et non une liste vide.
/// Lu comme une réponse vide : sinon la recherche passerait pour une panne de la clé.
///
/// Statuts : 401 et 403 = clé refusée ; 402 = paiement sans clé reconnue, lu de même ; 429 = trop
/// de requêtes OU crédit épuisé, la clé est reconnue dans les deux cas.
///
/// Conservation : chaque résultat est marqué `excerptIsTransient`, comme ceux de Brave. L'article
/// 4.1 des conditions ne permet de garder le contenu que le temps de l'analyse : l'historique et les
/// favoris n'en gardent que le titre et le lien.
///
/// CONCURRENCE : `nonisolated` + `@concurrent` sur `search` (voir `ScrapeService`).
nonisolated struct LinkupSearchProvider: WebSearchProviding, SearchKeyValidating {
    static let host = "api.linkup.so"
    static let path = "/v1/search"
    static let maxResultsLimit = 20
    static let depth = "fast"
    /// Environ 1 000 caractères, la borne d'un extrait dans Triva (`SearXNGTextLimits.excerpt`).
    static let maxTokensPerSnippet = 256
    static let noResultCode = "SEARCH_QUERY_NO_RESULT"

    let kind: WebSearchSourceKind = .linkup

    private let apiKey: SearchSecret
    private let requester: any HTTPDataRequesting

    init(apiKey: String, requester: any HTTPDataRequesting = URLSessionDataRequester.search) {
        self.apiKey = SearchSecret(apiKey)
        self.requester = requester
    }

    @concurrent
    func search(query: String, options: WebSearchOptions) async throws -> SearXNGSearchResponse {
        guard !apiKey.isEmpty else { throw WebSearchError.missingKey }
        guard BYOKSearchHTTP.trimmedQuery(query) != nil else { return BYOKSearchHTTP.emptyResponse }

        let request = try buildRequest(query: query, options: options)
        var foundNothing = false
        do {
            let data = try await BYOKSearchHTTP.send(request, via: requester) { status, body in
                foundNothing = Self.meansNoResult(status: status, body: body)
                return Self.classify(status: status)
            }
            return try Self.parse(data, maxResults: options.maxResults)
        } catch where foundNothing {
            return BYOKSearchHTTP.emptyResponse
        }
    }

    func validateKey() async throws -> SearchKeyValidationOutcome {
        try await BYOKSearchHTTP.validate(self)
    }

    // MARK: - Requête

    func buildRequest(query: String, options: WebSearchOptions) throws -> URLRequest {
        let url = try BYOKSearchHTTP.makeURL(host: Self.host, path: Self.path, queryItems: [])
        let body = RequestBody(
            q: BYOKSearchHTTP.trimmedQuery(query) ?? query,
            depth: Self.depth,
            outputType: "searchResults",
            maxResults: BYOKSearchHTTP.clamp(options.maxResults, to: 1...Self.maxResultsLimit),
            maxTokensPerSnippet: Self.maxTokensPerSnippet,
            includeImages: false
        )

        var request = URLRequest(url: url, timeoutInterval: BYOKSearchHTTP.timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey.value)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            request.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw WebSearchError.invalidResponse
        }
        return request
    }

    // MARK: - Réponse

    static func classify(status: Int) -> WebSearchError {
        status == 402 ? .unauthorized : BYOKSearchHTTP.defaultError(forStatus: status)
    }

    /// Les autres 400 (paramètre refusé) restent des erreurs : seul le code documenté compte.
    static func meansNoResult(status: Int, body: Data) -> Bool {
        guard status == 400, let failure = try? JSONDecoder().decode(FailureBody.self, from: body) else { return false }
        return failure.error.code == noResultCode
    }

    static func parse(_ data: Data, maxResults: Int) throws -> SearXNGSearchResponse {
        let decoded = try BYOKSearchHTTP.decode(ResponseBody.self, from: data)
        let results = (decoded.results ?? []).compactMap { item -> SearXNGSearchResult? in
            // Une image n'a pas de texte à citer. Non demandées (`includeImages`), écartées quand même.
            guard item.type != "image",
                  var result = BYOKSearchHTTP.makeResult(title: item.name, url: item.url, content: item.content)?.bounded
            else { return nil }
            result.excerptIsTransient = true
            return result
        }
        let capped = Array(results.prefix(max(1, maxResults)))
        return SearXNGSearchResponse(results: capped, suggestions: [])
    }

    // MARK: - Formats JSON

    nonisolated private struct RequestBody: Encodable {
        let q: String
        let depth: String
        let outputType: String
        let maxResults: Int
        let maxTokensPerSnippet: Int
        let includeImages: Bool
    }

    nonisolated private struct ResponseBody: Decodable {
        let results: [Item]?
    }

    nonisolated private struct Item: Decodable {
        let type: String?
        let name: String?
        let url: String?
        let content: String?
    }

    nonisolated private struct FailureBody: Decodable {
        nonisolated struct Details: Decodable {
            let code: String?
        }

        let error: Details
    }
}
