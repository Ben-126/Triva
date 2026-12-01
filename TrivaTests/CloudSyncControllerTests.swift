//
//  CloudSyncControllerTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 : le chef d'orchestre de la synchronisation. Garde-fou principal : tant que
//  `CloudSyncConfiguration.containerIdentifier == nil`, AUCUN fournisseur d'état de compte n'est créé (créer un
//  `CKContainer` sans l'entitlement iCloud fait planter l'app). Les fournisseurs de ces tests sont des faux.
//

import Testing
import Foundation
import SwiftData
@testable import Triva

private final class FakeAccount: CloudAccountStatusProviding, @unchecked Sendable {
    let changeNotificationName = Notification.Name("triva.test.account-changed")
    nonisolated(unsafe) var state: CloudAccountState
    nonisolated init(_ state: CloudAccountState) { self.state = state }
    nonisolated func status() async -> CloudAccountState { state }
}

@MainActor
private final class ModeRecorder {
    private(set) var modes: [CloudSyncMode] = []
    var failFor: Set<CloudSyncMode> = []
    func open(_ mode: CloudSyncMode) throws -> ModelContainer {
        modes.append(mode)
        if failFor.contains(mode) { throw TrivaModelContainerError.creationFailed("panne simulée") }
        return try TrivaModelContainer.makeInMemory()
    }
}

@MainActor
private struct Harness {
    let storage: TrivaStorage
    let recorder: ModeRecorder
    let preference: CloudSyncPreference
    let center: NotificationCenter
    let account: FakeAccount
    let favorites: FavoritesStore
    let monitor: CloudSyncEventMonitor
    let controller: CloudSyncController

    init(containerID: String?, wantsSync: Bool, account state: CloudAccountState, providerCalls: ProviderCalls = ProviderCalls()) {
        let defaults = UserDefaults(suiteName: "triva-k2-\(UUID().uuidString)")!
        preference = CloudSyncPreference(defaults: defaults)
        preference.isEnabled = wantsSync
        let recorder = ModeRecorder()
        self.recorder = recorder
        let initial = CloudSyncMode.launchMode(containerID: containerID, userWantsSync: wantsSync)
        storage = TrivaStorage(modeOpener: { try recorder.open($0) }, initialMode: initial, retryDelaysMilliseconds: [], pause: { _ in })
        favorites = FavoritesStore(storage: storage)
        center = NotificationCenter()
        monitor = CloudSyncEventMonitor(center: center)
        let fake = FakeAccount(state)
        account = fake
        controller = CloudSyncController(
            storage: storage,
            deduplicator: favorites,
            preference: preference,
            containerIdentifier: containerID,
            monitor: monitor,
            center: center,
            makeAccountProvider: { id in
                providerCalls.record(id)
                return fake
            }
        )
    }
}

@MainActor
private final class ProviderCalls {
    private(set) var identifiers: [String?] = []
    func record(_ id: String?) { identifiers.append(id) }
}

@MainActor
@Suite("CloudSyncController : prêt à brancher")
struct CloudSyncControllerTests {
    @Test("Sans identifiant de conteneur : aucun fournisseur de compte créé, base locale, section masquée, même si la préférence est allumée")
    func nilContainerCreatesNothing() async {
        let calls = ProviderCalls()
        let harness = Harness(containerID: nil, wantsSync: true, account: .available, providerCalls: calls)
        await harness.controller.start()
        #expect(calls.identifiers.isEmpty)
        #expect(harness.controller.isAvailable == false)
        #expect(harness.storage.syncMode == .localOnly)
        #expect(harness.recorder.modes == [.localOnly])
    }

    @Test("Sans identifiant : demander d'allumer la synchro est refusé et ne touche à rien")
    func enablingWithoutContainerIsRefused() async {
        let calls = ProviderCalls()
        let harness = Harness(containerID: nil, wantsSync: false, account: .available, providerCalls: calls)
        await #expect(throws: CloudSyncController.ChangeError.unavailable) { try await harness.controller.setSyncEnabled(true) }
        #expect(harness.preference.isEnabled == false)
        #expect(calls.identifiers.isEmpty)
        #expect(harness.recorder.modes == [.localOnly])
    }

    @Test("Le vrai fabricant de fournisseurs rend nil sans identifiant (aucun CKContainer possible)")
    func realFactoryReturnsNilForNil() {
        #expect(CloudAccountStatusProviders.make(containerIdentifier: nil) == nil)
        #expect(CloudAccountStatusProviders.make(containerIdentifier: "") == nil)
    }

    @Test("Identifiant + préférence + compte disponible : la base est ouverte en mode iCloud")
    func availableAccountKeepsICloud() async {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .available)
        await harness.controller.start()
        #expect(harness.storage.syncMode == .iCloud(containerID: "iCloud.test"))
        #expect(harness.controller.accountState == .available)
    }

    @Test("Aucun compte iCloud : retour en local, la préférence de l'utilisateur est conservée")
    func noAccountFallsBackToLocal() async {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .noAccount)
        await harness.controller.start()
        #expect(harness.storage.syncMode == .localOnly)
        #expect(harness.preference.isEnabled)
        #expect(harness.controller.accountState == .noAccount)
    }

    @Test("Le compte change (notification) : le mode est recalculé")
    func accountChangeReevaluates() async throws {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .noAccount)
        await harness.controller.start()
        #expect(harness.storage.syncMode == .localOnly)
        harness.account.state = .available
        harness.center.post(name: harness.account.changeNotificationName, object: nil)
        try await waitUntil { harness.storage.syncMode.isICloud }
        #expect(harness.storage.syncMode == .iCloud(containerID: "iCloud.test"))
    }

    @Test("Allumer : compte disponible, la base passe en iCloud et la préférence est enregistrée")
    func enableSwitchesToICloud() async throws {
        let harness = Harness(containerID: "iCloud.test", wantsSync: false, account: .available)
        await harness.controller.start()
        try await harness.controller.setSyncEnabled(true)
        #expect(harness.preference.isEnabled)
        #expect(harness.storage.syncMode == .iCloud(containerID: "iCloud.test"))
    }

    @Test("Allumer sans compte : refusé avec la raison, rien ne change")
    func enableWithoutAccountIsRefused() async {
        let harness = Harness(containerID: "iCloud.test", wantsSync: false, account: .noAccount)
        await harness.controller.start()
        await #expect(throws: CloudSyncController.ChangeError.accountUnavailable(.noAccount)) {
            try await harness.controller.setSyncEnabled(true)
        }
        #expect(harness.preference.isEnabled == false)
        #expect(harness.storage.syncMode == .localOnly)
    }

    @Test("Allumer alors que la réouverture échoue : préférence remise à éteint, base inchangée")
    func enableFailureRevertsPreference() async {
        let harness = Harness(containerID: "iCloud.test", wantsSync: false, account: .available)
        harness.recorder.failFor = [.iCloud(containerID: "iCloud.test")]
        await harness.controller.start()
        await #expect(throws: CloudSyncController.ChangeError.self) { try await harness.controller.setSyncEnabled(true) }
        #expect(harness.preference.isEnabled == false)
        #expect(harness.storage.syncMode == .localOnly)
        #expect(harness.storage.isAvailable)
    }

    @Test("Arrêter : retour en local, la préférence s'éteint, rien n'est supprimé (la copie iCloud reste)")
    func stopKeepsTheData() async throws {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .available)
        await harness.controller.start()
        let history = ChatHistoryStore(storage: harness.storage)
        let conversation = try history.createConversation(title: "Reste")
        _ = conversation
        try await harness.controller.setSyncEnabled(false)
        #expect(harness.preference.isEnabled == false)
        #expect(harness.storage.syncMode == .localOnly)
        // La nouvelle base de test est un conteneur en mémoire neuf : ce qui compte ici est qu'aucun effacement
        // n'ait été demandé par le contrôleur (il n'a ni store ni effaceur).
        #expect(harness.recorder.modes.last == .localOnly)
    }

    @Test("Changement distant : révision des stores incrémentée et doublons de favoris retirés")
    func remoteChangeRefreshesAndDeduplicates() async throws {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .available)
        await harness.controller.start()
        let context = harness.storage.container.mainContext
        let message = UUID()
        for seconds in [100.0, 200.0] {
            context.insert(StoredFavorite(messageID: message, conversationID: nil, question: "Q", answer: "A", savedAt: Date(timeIntervalSince1970: seconds)))
        }
        try context.save()
        let before = harness.favorites.revision
        harness.controller.handleRemoteChange()
        #expect(harness.favorites.revision > before)
        #expect(try harness.favorites.favorites().count == 1)
        #expect(harness.storage.remoteChangeCount == 1)
    }

    @Test("Un import réussi (événement) appelle le même traitement")
    func importEventTriggersRemoteChange() async {
        let harness = Harness(containerID: "iCloud.test", wantsSync: true, account: .available)
        await harness.controller.start()
        harness.monitor.record(CloudSyncEvent(kind: .import, startDate: .now, endDate: .now, succeeded: true, errorDescription: nil))
        #expect(harness.storage.remoteChangeCount == 1)
    }
}

@MainActor
private func waitUntil(timeout: Duration = .seconds(3), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
}
