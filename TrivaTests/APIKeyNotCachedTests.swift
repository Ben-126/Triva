//
//  APIKeyNotCachedTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 10/11/2026.
//

import Testing
import Foundation
@testable import Triva

/// Répond 200 « cachable par l'appareil » (`Cache-Control: private`) à toute requête, sans réseau. Mesuré : une session
/// range ces réponses comme celles d'un vrai serveur local, corps de la requête POST compris.
private final class CacheableStubProtocol: URLProtocol, @unchecked Sendable {
    static let answer = "reponse-de-test"

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Cache-Control": "private", "Content-Type": "application/json"]
              ) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
        client?.urlProtocol(self, didLoad: Data(#"{"choices":[{"message":{"content":"\#(Self.answer)"}}]}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
@Suite("Clés API jamais écrites dans le cache HTTP", .serialized)
struct APIKeyNotCachedTests {
    private static let key = "cle-de-test"
    private static let question = "question-de-test"
    /// Capacité où `URLSession` écrit vraiment sur le disque. Avec 2 ou 5 Mo, elle ne garde ces réponses qu'en
    /// mémoire (mesuré) : l'ancienne version de ces tests, à 2 Mo, concluait à tort que rien n'était écrit.
    private static let ordinaryDiskCapacity = 50_000_000

    // MARK: Réglages réels de l'app

    @Test("OpenAICompatibleClient : la session par défaut n'a pas de URLCache")
    func openAICompatibleClientDefaultSessionIsUncached() {
        #expect(OpenAICompatibleClient().urlSession.configuration.urlCache == nil)
    }

    @Test("PerplexityAgentClient : la session par défaut n'a pas de URLCache")
    func perplexityClientDefaultSessionIsUncached() {
        #expect(PerplexityAgentClient().urlSession.configuration.urlCache == nil)
    }

    /// Les tests tournent DANS l'app : `TrivaApp.init` a déjà été exécuté, c'est donc le vrai branchement qui est
    /// vérifié. `.default` est la configuration du paquet ClaudeForFoundationModels, que Triva ne peut pas remplacer.
    @Test("TrivaApp.init a installé un cache nul, y compris pour les sessions .shared et .default")
    func appInstallsANullSharedCache() throws {
        let caches = [
            URLCache.shared,
            try #require(URLSession.shared.configuration.urlCache),
            try #require(URLSessionConfiguration.default.urlCache),
        ]
        for cache in caches {
            #expect(cache.memoryCapacity == 0)
            #expect(cache.diskCapacity == 0)
        }
    }

    // MARK: Ce qui arrive vraiment sur le disque

    /// Session `.default` sans réseau, sur un cache jetable : jamais le vrai `Cache.db`.
    private func makeSession(diskCapacity: Int) -> (session: URLSession, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: "triva-key-cache-\(UUID().uuidString)")
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: diskCapacity, diskCapacity: diskCapacity, directory: directory)
        configuration.protocolClasses = [CacheableStubProtocol.self]
        return (URLSession(configuration: configuration), directory)
    }

    /// Textes de test présents en clair dans les fichiers du dossier (`Cache.db`, son journal, `fsCachedData`).
    private func traces(in directory: URL) -> Set<String> {
        let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        let contents = files.compactMap { try? Data(contentsOf: $0) }
        return Set([Self.key, Self.question, CacheableStubProtocol.answer].filter { text in
            contents.contains { $0.range(of: Data(text.utf8)) != nil }
        })
    }

    nonisolated enum ClientKind: CaseIterable, Sendable { case openAICompatible, perplexity }

    private func makeClient(_ kind: ClientKind, session: URLSession) -> any OpenAICompatibleRequesting {
        switch kind {
        case .openAICompatible: OpenAICompatibleClient(urlSession: session)
        case .perplexity: PerplexityAgentClient(urlSession: session)
        }
    }

    /// Le cache nul est celui que `TrivaApp.init` installe : seule protection du paquet ClaudeForFoundationModels.
    @Test("Un POST laisse clé, question et réponse dans un cache ordinaire, et rien dans un cache nul", arguments: ClientKind.allCases)
    func nullCacheKeepsNothing(kind: ClientKind) async throws {
        let ordinary = makeSession(diskCapacity: Self.ordinaryDiskCapacity)
        let null = makeSession(diskCapacity: 0)
        defer {
            try? FileManager.default.removeItem(at: ordinary.directory)
            try? FileManager.default.removeItem(at: null.directory)
        }
        let baseURL = try #require(URL(string: "https://api.exemple.test/v1"))

        // Le cache nul d'abord : quand le témoin est écrit, il a eu au moins autant de temps pour l'être.
        for session in [null.session, ordinary.session] {
            // La réponse n'est pas au format Perplexity : l'échec au décodage n'importe pas, la requête est partie.
            _ = try? await makeClient(kind, session: session)
                .generate(baseURL: baseURL, apiKey: Self.key, model: "fast", prompt: Self.question)
        }

        // Témoin : l'écriture sur le disque est différée, on l'attend. Sans lui, « rien » ne prouverait rien.
        let everything: Set = [Self.key, Self.question, CacheableStubProtocol.answer]
        let deadline = ContinuousClock.now + .seconds(20)
        while traces(in: ordinary.directory) != everything, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(traces(in: ordinary.directory) == everything)
        #expect(traces(in: null.directory).isEmpty)
    }
}
