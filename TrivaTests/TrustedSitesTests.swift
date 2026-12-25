//
//  TrustedSitesTests.swift
//  TrivaTests
//
//  Lot cyber C7 : un site ouvert une fois depuis une réponse s'ouvre ensuite sans confirmation.
//

import Foundation
import SwiftData
import Testing
@testable import Triva

@Suite("Sites autorisés : décision (cyber C7)")
struct TrustedSiteDecisionTests {
    private static func decision(_ link: String, trusted: Set<String>, sources: [String] = []) throws -> ExternalLinkDecision {
        ExternalLinkDecision.decide(
            for: try #require(URL(string: link)),
            sources: sources.map {
                SearXNGSearchResult(
                    title: "Source", url: $0, content: nil,
                    imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil
                )
            },
            trustedHosts: trusted
        )
    }

    @Test(
        "Hôte exact retenu, en https : ouvert sans confirmation, à l'adresse écrite",
        arguments: [
            ("https://exemple.fr/page?a=1", "exemple.fr"),
            ("https://EXEMPLE.fr/", "exemple.fr"),
            ("https://exemple.fr:443/", "exemple.fr"),
            ("https://münchen.de/", "xn--mnchen-3ya.de"),
        ]
    )
    func trustedHostOpens(link: String, host: String) throws {
        let url = try #require(URL(string: link))
        #expect(ExternalLinkDecision.rememberableHost(of: url) == host)
        #expect(try Self.decision(link, trusted: [host]) == .open(url))
        guard case .confirm = try Self.decision(link, trusted: []) else {
            Issue.record("sans mémoire, la confirmation reste demandée")
            return
        }
    }

    @Test(
        "Hôte retenu, mais adresse qui n'est pas exactement ce site en https : toujours confirmée",
        arguments: [
            "http://exemple.fr/", "https://moi@exemple.fr/", "https://moi:secret@exemple.fr/", "https://@exemple.fr/",
            "https://exemple.fr:8443/", "https://www.exemple.fr/", "https://exemple.fr./", "https://exemple.fr.evil.example/",
            "https://fr/", "https://exemple.fr@evil.example/", "mailto:a@exemple.fr",
        ]
    )
    func otherAddressesStillAsk(link: String) throws {
        guard case .confirm = try Self.decision(link, trusted: ["exemple.fr"]) else {
            Issue.record("attendu : confirmation pour \(link)")
            return
        }
    }

    @Test(
        "Adresse jamais retenue : http, identifiant, port, courriel, hôte en « % »",
        arguments: [
            "http://exemple.fr/", "https://moi@exemple.fr/", "https://:secret@exemple.fr/", "https://@exemple.fr/",
            "https://exemple.fr:8443/", "mailto:a@exemple.fr", "https://%D0%B0pple.com/", "https:///chemin",
        ]
    )
    func neverRemembered(link: String) throws {
        #expect(ExternalLinkDecision.rememberableHost(of: try #require(URL(string: link))) == nil)
    }

    @Test(
        "Adresse locale ou raccourcisseur : jamais retenu, confirmé même si la mémoire le contenait (choix de Ben, 2026-12-25)",
        arguments: [
            "https://192.168.1.1/", "https://nas.local/", "https://box/", "https://[::1]/", "https://127.1/",
            "https://bit.ly/abc", "https://BIT.LY/abc", "https://www.bit.ly/abc", "https://bit.ly./abc", "https://t.co/abc", "https://tinyurl.com/abc",
        ]
    )
    func localAndShortenersAlwaysAsk(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(ExternalLinkDecision.rememberableHost(of: url) == nil)
        let host = try #require(url.normalizedHost)
        guard case .confirm = try Self.decision(link, trusted: [host]) else {
            Issue.record("attendu : confirmation pour \(link)")
            return
        }
    }

    @Test("Un nom qui ressemble à un raccourcisseur reste mémorisable", arguments: ["https://habit.ly/", "https://bit.ly.exemple.fr/", "https://not.com/"])
    func lookalikesOfShortenersAreRemembered(link: String) throws {
        #expect(ExternalLinkDecision.rememberableHost(of: try #require(URL(string: link))) != nil)
    }

    @Test("Un hôte en « % » reste ignoré, même si la mémoire le contenait")
    func percentHostStaysDiscarded() throws {
        #expect(try Self.decision("https://%D0%B0pple.com/", trusted: ["%d0%b0pple.com", "\u{0430}pple.com", "apple.com"]) == .discard)
    }

    @Test("Une source affichée garde la priorité : son adresse exacte, pas celle du modèle")
    func sourceComesFirst() throws {
        let decision = try Self.decision(
            "https://exemple.fr/?utm_x=SECRET", trusted: ["exemple.fr"], sources: ["https://exemple.fr"]
        )
        #expect(decision == .open(try #require(URL(string: "https://exemple.fr"))))
    }

    @Test("La confirmation dit quoi retenir : l'hôte d'un lien web, rien pour un courriel")
    func confirmationTellsWhatToRemember() throws {
        guard case .confirm(let web) = try Self.decision("https://Exemple.fr/a?b=c", trusted: []),
              case .confirm(let mail) = try Self.decision("mailto:a@exemple.fr", trusted: []) else {
            Issue.record("attendu : deux confirmations")
            return
        }
        #expect(web.rememberableHost == "exemple.fr")
        #expect(mail.rememberableHost == nil)
    }
}

@MainActor
@Suite("Sites autorisés : stockage (cyber C7)")
struct TrustedSitesStoreTests {
    private static func rows(_ container: ModelContainer) throws -> [String] {
        try ModelContext(container).fetch(FetchDescriptor<StoredTrustedSite>()).map(\.host).sorted()
    }

    @Test("Un site retenu est relu par un autre store sur la même base, sans doublon")
    func remembersOnce() throws {
        let container = try TrivaModelContainer.makeInMemory()
        let store = TrustedSitesStore(storage: TrivaStorage(container: container))
        #expect(store.trustedHosts.isEmpty)

        store.trust("exemple.fr")
        store.trust("exemple.fr")
        store.trust("autre.example")

        #expect(try Self.rows(container) == ["autre.example", "exemple.fr"])
        #expect(TrustedSitesStore(storage: TrivaStorage(container: container)).trustedHosts == ["exemple.fr", "autre.example"])
    }

    @Test("Seul l'hôte est stocké : ni date, ni adresse")
    func storesOnlyTheHost() {
        let entity = Schema(TrivaModelContainer.models).entitiesByName["StoredTrustedSite"]
        #expect(entity?.properties.map(\.name) == ["host"])
    }

    @Test("Base indisponible : aucun site autorisé, rien ne plante, l'effacement le dit")
    func unavailableStorageTrustsNothing() {
        let storage = TrivaStorage(
            opener: { throw TrivaModelContainerError.creationFailed("panne simulée") },
            retryDelaysMilliseconds: [],
            pause: { _ in }
        )
        let store = TrustedSitesStore(storage: storage)
        store.trust("exemple.fr")
        #expect(store.trustedHosts.isEmpty)
        #expect(throws: TrustedSitesStore.StoreError.storageUnavailable) { try store.deleteAll() }
    }

    @Test("deleteAll vide les sites, doublons venus d'iCloud compris, sans toucher aux favoris")
    func deleteAllRemovesDuplicates() throws {
        let container = try TrivaModelContainer.makeInMemory()
        let context = container.mainContext
        context.insert(StoredTrustedSite(host: "exemple.fr"))
        context.insert(StoredTrustedSite(host: "exemple.fr"))
        context.insert(StoredFavorite(messageID: UUID(), conversationID: nil, question: "Q", answer: "R", savedAt: .now))
        try context.save()

        try TrustedSitesStore(storage: TrivaStorage(container: container)).deleteAll()

        #expect(try Self.rows(container).isEmpty)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredFavorite>()) == 1)
    }
}

/// Base sur disque jetable, jamais celle de l'utilisateur.
@MainActor
private struct TrustedSiteDisk {
    let directory = FileManager.default.temporaryDirectory.appending(path: "triva-c7b-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func open(_ models: [any PersistentModel.Type]) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration = ModelConfiguration(
            TrivaModelContainer.configurationName, schema: schema, url: directory.appending(path: "test.store"),
            allowsSave: true, cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }
}

@MainActor
@Suite("Sites autorisés : migration de la base existante (cyber C7)")
struct TrustedSitesMigrationTests {
    /// Le schéma livré avant ce lot : les cinq mêmes classes, sans les sites autorisés.
    private static let previousModels: [any PersistentModel.Type] = [
        StoredConversation.self, StoredMessage.self, StoredSource.self, StoredFavorite.self, StoredFavoriteSource.self,
    ]

    /// Tout ce que la base contient, en texte comparable.
    private static func snapshot(_ container: ModelContainer) throws -> [String] {
        let history = ChatHistoryStore(container: container)
        let conversations = try history.conversations().flatMap { conversation in
            ["C|\(conversation.id)|\(conversation.title)|\(conversation.createdAt.timeIntervalSince1970)|\(conversation.updatedAt.timeIntervalSince1970)"]
                + conversation.orderedMessages.flatMap { message in
                    ["M|\(message.id)|\(message.roleRawValue)|\(message.text)|\(message.order)|\(message.createdAt.timeIntervalSince1970)"]
                        + message.orderedSources.map { "S|\($0.id)|\($0.title)|\($0.url)|\($0.snippet ?? "nil")|\($0.order)" }
                }
        }
        let favorites = try FavoritesStore(container: container).favorites().flatMap { favorite in
            ["F|\(favorite.id)|\(favorite.messageID)|\(favorite.question)|\(favorite.answer)|\(favorite.savedAt.timeIntervalSince1970)"]
                + favorite.orderedSources.map { "G|\($0.id)|\($0.title)|\($0.url)|\($0.order)" }
        }
        return conversations + favorites
    }

    @Test("La base créée par l'ancien schéma s'ouvre avec le nouveau, sans rien perdre, et retient un site")
    func previousStoreKeepsEverything() throws {
        let disk = try TrustedSiteDisk()
        defer { disk.remove() }
        let before: [String]
        do {
            let container = try disk.open(Self.previousModels)
            let history = ChatHistoryStore(container: container)
            for index in 0..<3 {
                let conversation = try history.createConversation(firstQuestion: "Question é\(index) ?")
                try history.appendUserMessage(to: conversation, text: "Question é\(index) ?")
                let answer = try history.appendAssistantMessage(
                    to: conversation, text: "Réponse \(index) [1][2]", sources: historyMakeSources(2), notes: StoredAnswerNotes()
                )
                if index > 0 { try FavoritesStore(container: container).toggle(answer) }
            }
            before = try Self.snapshot(container)
        }
        #expect(before.count == 3 + 6 + 6 + 2 + 4)

        do {
            let container = try disk.open(TrivaModelContainer.models)
            #expect(try Self.snapshot(container) == before)
            let store = TrustedSitesStore(storage: TrivaStorage(container: container))
            #expect(store.trustedHosts.isEmpty)
            store.trust("exemple.fr")
        }

        let reopened = try disk.open(TrivaModelContainer.models)
        #expect(TrustedSitesStore(storage: TrivaStorage(container: reopened)).trustedHosts == ["exemple.fr"])
        #expect(try Self.snapshot(reopened) == before)
    }
}

@MainActor
@Suite("Sites autorisés : « Tout effacer » et synchronisation (cyber C7)")
struct TrustedSitesEraseTests {
    private final class ExportSpy: CloudExportWaiting {
        private let onWait: @MainActor () -> Void
        init(_ onWait: @escaping @MainActor () -> Void) { self.onWait = onWait }
        func waitForExport(startedAfter: Date, timeout: Duration) async -> Bool {
            onWait()
            return true
        }
    }

    private struct FailingDeleter: AllDeleting {
        struct Failure: Error {}
        func deleteAll() throws { throw Failure() }
    }

    private func makeEraser(
        storage: TrivaStorage, trustedSites: any AllDeleting, exportWaiter: (any CloudExportWaiting)? = nil
    ) -> LocalDataEraser {
        LocalDataEraser(
            chatHistory: ChatHistoryStore(storage: storage),
            favorites: FavoritesStore(storage: storage),
            discoverCache: DiscoverNoCache(),
            urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
            storage: storage,
            clearBrowserData: { .completed },
            exportWaiter: exportWaiter,
            trustedSites: trustedSites
        )
    }

    @Test("Base sur disque : les sites partent d'un coup, et le même store en retient ensuite un nouveau")
    func erasedWithTheDatabase() async throws {
        let disk = try TrustedSiteDisk()
        defer { disk.remove() }
        let storage = TrivaStorage(opener: { try disk.open(TrivaModelContainer.models) }, retryDelaysMilliseconds: [], pause: { _ in })
        let store = TrustedSitesStore(storage: storage)
        store.trust("exemple.fr")
        #expect(store.trustedHosts == ["exemple.fr"])

        try await makeEraser(storage: storage, trustedSites: store).eraseAll()

        #expect(store.trustedHosts.isEmpty)
        store.trust("apres.example")
        #expect(store.trustedHosts == ["apres.example"])
    }

    @Test("La fabrique de l'app branche les sites autorisés")
    func appFactoryErasesTrustedSites() async throws {
        let defaults = try #require(TestDefaults.suite(named: "test.trustedSites.\(UUID().uuidString)"))
        let stores = TrivaSharedStores(
            userDefaults: defaults,
            container: try TrivaModelContainer.makeInMemory(),
            searchInstances: CustomInstanceStore(
                defaultInstances: [try #require(URL(string: "https://searx.example"))], userDefaults: defaults
            ),
            keyStore: NoKeyStore()
        )
        stores.trustedSites.trust("exemple.fr")
        #expect(stores.trustedSites.trustedHosts == ["exemple.fr"])

        try await stores.makeLocalDataEraser(urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0)).eraseAll()

        #expect(stores.trustedSites.trustedHosts.isEmpty)
    }

    /// Sans suppression objet par objet, iCloud garderait les sites et les renverrait à tous les appareils.
    @Test("Synchronisation allumée : les sites sont supprimés AVANT l'attente de l'envoi à iCloud")
    func erasedEverywhereWhenSyncIsOn() async throws {
        let container = try TrivaModelContainer.makeInMemory()
        let storage = TrivaStorage(
            modeOpener: { _ in container }, initialMode: .iCloud(containerID: "iCloud.test"),
            retryDelaysMilliseconds: [], pause: { _ in }, dataDeleter: { _ in }
        )
        let store = TrustedSitesStore(storage: storage)
        store.trust("exemple.fr")
        var hostsAtExport: Set<String>?
        #expect(store.trustedHosts == ["exemple.fr"])

        try await makeEraser(
            storage: storage, trustedSites: store, exportWaiter: ExportSpy { hostsAtExport = store.trustedHosts }
        ).eraseAll()

        #expect(hostsAtExport == [])
    }

    @Test("Synchronisation : le code reste éteint, sans conteneur iCloud")
    func syncStaysOff() {
        #expect(CloudSyncConfiguration.containerIdentifier == nil)
        #expect(TrivaModelContainer.sharedStorage.syncMode == .localOnly)
    }

    @Test("Des sites non effacés sont signalés, jamais « Tout a été effacé »")
    func failureIsReported() async throws {
        let storage = TrivaStorage(container: try TrivaModelContainer.makeInMemory())
        await #expect(throws: LocalDataEraseError.incomplete(failedSteps: [.trustedSites])) {
            try await makeEraser(storage: storage, trustedSites: FailingDeleter()).eraseAll()
        }
    }

    @Test("Un effacement de base sans effet est détecté aussi quand il ne reste que des sites")
    func remainingSitesAreCounted() throws {
        let container = try TrivaModelContainer.makeInMemory()
        let storage = TrivaStorage(
            opener: { container }, retryDelaysMilliseconds: [], pause: { _ in }, dataDeleter: { _ in }
        )
        container.mainContext.insert(StoredTrustedSite(host: "exemple.fr"))
        try container.mainContext.save()
        #expect(throws: TrivaStorage.EraseError.deleteFailed("1 éléments restants")) { try storage.eraseAllData() }
    }

    @Test("Message d'échec : textes existants, jamais « Le reste a été effacé » s'il reste des sites")
    func failureMessageIsHonest() {
        let alone = LocalDataEraseSection.incompleteMessage(failedSteps: [.trustedSites])
        #expect(alone.contains("Triva n'a pas pu tout effacer."))
        let withBrowser = LocalDataEraseSection.incompleteMessage(failedSteps: [.trustedSites, .browser])
        #expect(withBrowser.contains("Triva n'a pas pu tout effacer."))
        #expect(withBrowser.contains("Safari n'a pas répondu"))
        #expect(!withBrowser.contains("Le reste a été effacé"))
        for step in [LocalDataEraseStep.history, .favorites] {
            let mixed = LocalDataEraseSection.incompleteMessage(failedSteps: [step, .trustedSites])
            #expect(mixed.hasPrefix("Triva n'a pas pu tout effacer."))
            let without = LocalDataEraseSection.incompleteMessage(failedSteps: [step])
            #expect(!without.contains("Triva n'a pas pu tout effacer."))
        }
    }
}

private struct NoKeyStore: APIKeyStoring {
    func apiKey(account: String) throws -> String? { nil }
    func save(apiKey: String, account: String) throws {}
    func deleteAPIKey(account: String) throws {}
}
