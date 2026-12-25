//
//  MLXPinnedRevisionTests.swift
//  TrivaTests
//
//  Chaque modèle MLX du catalogue est téléchargé à un commit fixé : un dépôt modifié en amont n'atteint pas les
//  utilisateurs, et un modèle déjà là se recharge sans contacter Hugging Face. Aucune requête réelle : le Hub est
//  une doublure `URLProtocol` et le cache un dossier temporaire.
//

import Foundation
import MLXLMCommon
import Synchronization
import Testing
@testable import Triva

/// Commit public de `mlx-community/Qwen3-0.6B-4bit` relevé le 25/12/2026.
private let pinnedCommit = "73e3e38d981303bc594367cd910ea6eb48349da8"
private let testedRepo = "mlx-community/Qwen3-0.6B-4bit"

/// Doublure du Hub : un dépôt d'un seul fichier `config.json`, dont « main » vaut `pinnedCommit`.
private final class FakeHubProtocol: URLProtocol {
    struct State {
        var requests = 0
        var isOffline = false
    }

    static let state = Mutex(State())

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeHubProtocol.self]
        return URLSession(configuration: configuration)
    }

    static func reset(isOffline: Bool = false) {
        state.withLock { $0 = State(requests: 0, isOffline: isOffline) }
    }

    static var requestCount: Int { state.withLock { $0.requests } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let isOffline = Self.state.withLock { state in
            state.requests += 1
            return state.isOffline
        }
        guard !isOffline, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let isListing = url.path.hasPrefix("/api/")
        let body = Data((isListing ? #"[{"type":"file","path":"config.json","oid":"etag1","size":2}]"# : "{}").utf8)
        let headers = [
            "Content-Type": "application/json",
            "Content-Length": String(body.count),
            "ETag": "\"etag1\"",
            "X-Repo-Commit": pinnedCommit,
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if request.httpMethod != "HEAD" { client?.urlProtocol(self, didLoad: body) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
@Suite("MLX : commit fixé par modèle", .serialized)
struct MLXPinnedRevisionTests {
    private static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "triva-mlx-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private static func resolvedRevision(of entry: MLXModelCatalogEntry) throws -> String {
        guard case .id(let repo, let revision) = MLXProvider.resolvedConfiguration(for: entry).id else {
            throw MLXModelCatalogError.invalidFormat
        }
        #expect(repo == entry.huggingFaceRepo)
        return revision
    }

    private static func testedEntry() throws -> MLXModelCatalogEntry {
        try #require(try MLXModelCatalog.load().first { $0.huggingFaceRepo == testedRepo })
    }

    private static func download(revision: String, in directory: URL) async throws -> URL {
        try await MLXProvider.hubDownloader(session: FakeHubProtocol.session(), storageDirectory: directory).download(
            id: testedRepo,
            revision: revision,
            matching: ["*.json"],
            useLatest: false,
            progressHandler: { _ in }
        )
    }

    @Test("Chaque modèle du catalogue est résolu sur un commit de 40 chiffres hexadécimaux, jamais sur une branche")
    func everyModelIsPinned() throws {
        let catalog = try MLXModelCatalog.load()
        #expect(catalog.count == 7)
        for entry in catalog {
            let revision = try Self.resolvedRevision(of: entry)
            #expect(revision.count == 40 && revision.allSatisfy(\.isHexDigit), "\(entry.id) : \(revision)")
        }
    }

    @Test("Les poids sont cherchés dans l'instantané du commit fixé, sans référence « main » dans le cache")
    func weightsDirectoryIsTheCommitSnapshot() {
        let storage = Self.temporaryDirectory()

        let directory = MLXProvider.weightsDirectory(repoID: testedRepo, revision: pinnedCommit, storageDirectory: storage)

        #expect(directory.lastPathComponent == pinnedCommit)
        #expect(directory.deletingLastPathComponent().lastPathComponent == "snapshots")
    }

    @Test("Un modèle déjà téléchargé se recharge sans aucune requête")
    func secondLoadStaysOffTheNetwork() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let revision = try Self.resolvedRevision(of: try Self.testedEntry())
        FakeHubProtocol.reset()
        let first = try await Self.download(revision: revision, in: directory)
        #expect(FakeHubProtocol.requestCount > 0)

        FakeHubProtocol.reset()
        let second = try await Self.download(revision: revision, in: directory)

        #expect(FakeHubProtocol.requestCount == 0)
        #expect(second.standardizedFileURL == first.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: second.appending(path: "config.json").path))
    }

    @Test("Installation d'avant (cache rempli par « main ») : se charge hors connexion, puis plus aucune requête après un passage en ligne")
    func existingInstallKeepsItsCache() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let revision = try Self.resolvedRevision(of: try Self.testedEntry())
        FakeHubProtocol.reset()
        let old = try await Self.download(revision: "main", in: directory)

        FakeHubProtocol.reset(isOffline: true)
        let offline = try await Self.download(revision: revision, in: directory)
        #expect(offline.standardizedFileURL == old.standardizedFileURL)

        FakeHubProtocol.reset()
        _ = try await Self.download(revision: revision, in: directory)
        FakeHubProtocol.reset()
        _ = try await Self.download(revision: revision, in: directory)
        #expect(FakeHubProtocol.requestCount == 0)

        let weights = MLXProvider.weightsDirectory(repoID: testedRepo, revision: revision, storageDirectory: directory)
        #expect(weights.standardizedFileURL == old.standardizedFileURL)
    }
}
