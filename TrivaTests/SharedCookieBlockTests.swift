//
//  SharedCookieBlockTests.swift
//  TrivaTests
//
//  Lot cyber C7 : aucun cookie des fournisseurs d'IA ne reste sur l'appareil.
//

import Foundation
import Testing
#if os(macOS)
import WebKit
#endif
@testable import Triva

@Suite("Cookies des fournisseurs (cyber C7)")
struct SharedCookieBlockTests {
    /// Stockage en mémoire, jamais le vrai `HTTPCookieStorage.shared` de la machine.
    private static func makeStorage() throws -> HTTPCookieStorage {
        try #require(URLSessionConfiguration.ephemeral.httpCookieStorage)
    }

    private static func cookie(_ name: String) throws -> HTTPCookie {
        try #require(HTTPCookie(properties: [
            .name: name, .value: "essai", .domain: "ia.example", .path: "/", .expires: Date.now.addingTimeInterval(86_400),
        ]))
    }

    private static func names(_ storage: HTTPCookieStorage) -> [String] { (storage.cookies ?? []).map(\.name) }

    @Test("Après l'installation, un nouveau cookie est refusé")
    func installRefusesNewCookies() throws {
        let storage = try Self.makeStorage()
        // Comme une réponse HTTP : `setCookie(_:)` seul, sur un stockage en mémoire, ne regarde pas la règle (constaté).
        let site = try #require(URL(string: "https://ia.example/"))
        // Témoin : par le même appel, un cookie est bien rangé tant que rien n'est installé.
        storage.setCookies([try Self.cookie("avant")], for: site, mainDocumentURL: site)
        #expect(Self.names(storage) == ["avant"])

        SharedCookieBlock.install(on: storage)
        storage.setCookies([try Self.cookie("apres")], for: site, mainDocumentURL: site)

        #expect(!Self.names(storage).contains("apres"))
        #expect(storage.cookieAcceptPolicy == .never)
    }

    /// `.never` seul n'y suffit pas : les cookies déjà là partiraient encore avec chaque requête (mesuré).
    @Test("L'installation retire aussi les cookies des versions précédentes")
    func installRemovesOldCookies() throws {
        let storage = try Self.makeStorage()
        storage.setCookie(try Self.cookie("ancien"))
        SharedCookieBlock.install(on: storage)
        #expect(Self.names(storage).isEmpty)
    }

    @Test("Les sessions .default (paquet Claude) utilisent bien le stockage visé")
    func defaultSessionsUseTheSharedStorage() {
        #expect(URLSessionConfiguration.default.httpCookieStorage === HTTPCookieStorage.shared)
    }

    @MainActor
    @Test("« Tout effacer » vide le stockage de cookies donné")
    func eraserClearsCookies() async throws {
        struct NothingToDelete: AllDeleting { func deleteAll() throws {} }
        let storage = try Self.makeStorage()
        storage.setCookie(try Self.cookie("ancien"))
        try await LocalDataEraser(
            chatHistory: NothingToDelete(),
            favorites: NothingToDelete(),
            discoverCache: DiscoverNoCache(),
            urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
            clearBrowserData: { .completed },
            cookieStorage: storage
        ).eraseAll()
        #expect(Self.names(storage).isEmpty)
    }

    #if os(macOS)
    /// Mesuré : `.never` est gardé sur le disque et, au lancement suivant, WebKit la reprend pour ses propres
    /// stockages. Le navigateur intégré demande donc explicitement ses cookies, sinon les sites y casseraient.
    @MainActor
    @Test("Le navigateur intégré du Mac accepte les cookies, dans un stockage non persistant")
    func macBrowserAllowsCookies() async {
        let store = MacBrowserWindowContent.makeConfiguration().websiteDataStore
        #expect(!store.isPersistent)
        #expect(await store.httpCookieStore.cookiePolicy == .allow)
    }
    #endif
}
