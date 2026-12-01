//
//  TrivaStorageSyncModeTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 : `TrivaStorage` rouvre la base quand le mode de synchronisation change (même chemin
//  que `eraseAllData()`), jamais deux conteneurs sur le même fichier, retour au mode précédent si ça échoue.
//  Tous les ouvreurs de ces tests ouvrent un conteneur LOCAL : aucun CKContainer, aucun entitlement iCloud.
//

import Testing
import Foundation
import SwiftData
@testable import Triva

@MainActor
private final class ModeOpener {
    private(set) var requestedModes: [CloudSyncMode] = []
    var failFor: Set<CloudSyncMode> = []
    private let makeContainer: @MainActor () throws -> ModelContainer

    init(makeContainer: @escaping @MainActor () throws -> ModelContainer = { try TrivaModelContainer.makeInMemory() }) {
        self.makeContainer = makeContainer
    }

    func open(_ mode: CloudSyncMode) throws -> ModelContainer {
        requestedModes.append(mode)
        if failFor.contains(mode) { throw TrivaModelContainerError.creationFailed("panne simulée \(mode)") }
        return try makeContainer()
    }
}

@MainActor
private func makeStorage(_ opener: ModeOpener, initial: CloudSyncMode = .localOnly) -> TrivaStorage {
    TrivaStorage(modeOpener: { try opener.open($0) }, initialMode: initial, retryDelaysMilliseconds: [], pause: { _ in })
}

private let cloud = CloudSyncMode.iCloud(containerID: "iCloud.test")

@MainActor
@Suite("TrivaStorage : changement de mode de synchronisation")
struct TrivaStorageSyncModeTests {
    @Test("Au lancement, la base est ouverte avec le mode initial")
    func opensWithInitialMode() {
        let opener = ModeOpener()
        let storage = makeStorage(opener, initial: cloud)
        #expect(opener.requestedModes == [cloud])
        #expect(storage.syncMode == cloud)
        #expect(storage.isAvailable)
    }

    @Test("Le constructeur historique (ouvreur sans mode) reste local")
    func legacyInitIsLocal() throws {
        let storage = TrivaStorage(opener: { try TrivaModelContainer.makeInMemory() }, retryDelaysMilliseconds: [], pause: { _ in })
        #expect(storage.syncMode == .localOnly)
        #expect(storage.isAvailable)
    }

    @Test("Changer de mode rouvre la base avec le nouveau mode et change la génération")
    func applyReopens() throws {
        let opener = ModeOpener()
        let storage = makeStorage(opener)
        let generation = storage.generation
        try storage.applySyncMode(cloud)
        #expect(storage.syncMode == cloud)
        #expect(opener.requestedModes == [.localOnly, cloud])
        #expect(storage.generation == generation + 1)
        #expect(storage.isAvailable)
    }

    @Test("Demander le mode déjà actif ne rouvre rien")
    func sameModeIsNoOp() throws {
        let opener = ModeOpener()
        let storage = makeStorage(opener)
        let generation = storage.generation
        try storage.applySyncMode(.localOnly)
        #expect(opener.requestedModes == [.localOnly])
        #expect(storage.generation == generation)
    }

    @Test("Si la réouverture échoue : on revient au mode précédent, la base reste disponible, l'erreur est levée")
    func failedApplyRestoresPreviousMode() {
        let opener = ModeOpener()
        opener.failFor = [cloud]
        let storage = makeStorage(opener)
        #expect(throws: TrivaStorage.SyncModeError.self) { try storage.applySyncMode(cloud) }
        #expect(storage.syncMode == .localOnly)
        #expect(storage.isAvailable)
        #expect(opener.requestedModes == [.localOnly, cloud, .localOnly])
    }

    @Test("Conteneur injecté (tests, aperçus) : rouvrir n'est pas supporté, aucun changement")
    func injectedContainerCannotReopen() throws {
        let storage = TrivaStorage(container: try TrivaModelContainer.makeInMemory())
        #expect(throws: TrivaStorage.SyncModeError.reopeningNotSupported) { try storage.applySyncMode(cloud) }
        #expect(storage.syncMode == .localOnly)
    }

    @Test("Base indisponible : on ne change rien")
    func unavailableStorageRefuses() {
        let opener = ModeOpener()
        opener.failFor = [.localOnly]
        let storage = makeStorage(opener)
        #expect(storage.isAvailable == false)
        #expect(throws: TrivaStorage.SyncModeError.storageUnavailable) { try storage.applySyncMode(cloud) }
    }

    @Test("Les changements venus d'iCloud incrémentent la révision des DEUX stores")
    func remoteChangesBumpRevisions() throws {
        let storage = makeStorage(ModeOpener())
        let history = ChatHistoryStore(storage: storage)
        let favorites = FavoritesStore(storage: storage)
        let (h, f) = (history.revision, favorites.revision)
        storage.noteRemoteChange()
        #expect(storage.remoteChangeCount == 1)
        #expect(history.revision == h + 1)
        #expect(favorites.revision == f + 1)
    }

    @Test("Preuve sur un vrai fichier SQLite : l'historique et les favoris survivent à la réouverture par changement de mode")
    func dataSurvivesModeReopening() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "triva-k2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "K2.store")
        let opener = ModeOpener {
            let schema = Schema(TrivaModelContainer.models)
            let configuration = ModelConfiguration("TrivaK2", schema: schema, url: url, allowsSave: true, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: configuration)
        }
        let storage = makeStorage(opener)
        let history = ChatHistoryStore(storage: storage)
        let favorites = FavoritesStore(storage: storage)
        let conversation = try history.createConversation(title: "Avant")
        try history.appendUserMessage(to: conversation, text: "Question")
        let answer = try history.appendAssistantMessage(to: conversation, text: "Réponse", sources: [])
        _ = try favorites.mark(answer)
        let conversationID = conversation.id

        try storage.applySyncMode(cloud)
        try storage.applySyncMode(.localOnly)

        let reloaded = try #require(try history.conversation(with: conversationID))
        #expect(reloaded.orderedMessages.map(\.text) == ["Question", "Réponse"])
        #expect(try favorites.favorites().count == 1)
    }
}
