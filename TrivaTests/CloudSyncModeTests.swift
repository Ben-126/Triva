//
//  CloudSyncModeTests.swift
//  TrivaTests
//
//  Chantier 2.3, mission K2 : le choix pur entre « local seulement » et « iCloud », et l'interrupteur de code
//  (`CloudSyncConfiguration.containerIdentifier == nil` tant que le compte payant n'existe pas).
//

import Testing
import Foundation
import SwiftData
import CloudKit
@testable import Triva

@Suite("CloudSyncMode : choix de la base")
struct CloudSyncModeTests {
    private static let allAccounts: [CloudAccountState] = [
        .available, .noAccount, .restricted, .temporarilyUnavailable, .undetermined,
    ]

    @Test("Sans identifiant de conteneur : TOUJOURS local, quels que soient le souhait et le compte", arguments: allAccounts, [true, false])
    func nilContainerIsAlwaysLocal(account: CloudAccountState, userWantsSync: Bool) {
        let mode = CloudSyncMode.resolve(containerID: nil, userWantsSync: userWantsSync, account: account)
        #expect(mode == .localOnly)
    }

    @Test("Avec identifiant mais sans demande de l'utilisateur : local (opt-in)", arguments: allAccounts)
    func notRequestedIsLocal(account: CloudAccountState) {
        #expect(CloudSyncMode.resolve(containerID: "iCloud.test", userWantsSync: false, account: account) == .localOnly)
    }

    @Test("Avec identifiant et demande : iCloud seulement si le compte est disponible")
    func requestedNeedsAnAvailableAccount() {
        #expect(CloudSyncMode.resolve(containerID: "iCloud.test", userWantsSync: true, account: .available) == .iCloud(containerID: "iCloud.test"))
        for account in Self.allAccounts where account != .available {
            #expect(CloudSyncMode.resolve(containerID: "iCloud.test", userWantsSync: true, account: account) == .localOnly)
        }
    }

    @Test("Un identifiant vide est traité comme absent")
    func emptyContainerIDIsAbsent() {
        #expect(CloudSyncMode.resolve(containerID: "", userWantsSync: true, account: .available) == .localOnly)
        #expect(CloudSyncMode.launchMode(containerID: "", userWantsSync: true) == .localOnly)
    }

    @Test("Mode du lancement (compte encore inconnu) : iCloud seulement si identifiant ET demande")
    func launchMode() {
        #expect(CloudSyncMode.launchMode(containerID: nil, userWantsSync: true) == .localOnly)
        #expect(CloudSyncMode.launchMode(containerID: "iCloud.test", userWantsSync: false) == .localOnly)
        #expect(CloudSyncMode.launchMode(containerID: "iCloud.test", userWantsSync: true) == .iCloud(containerID: "iCloud.test"))
    }

    @Test("Interrupteur de code : aujourd'hui aucun conteneur iCloud, donc rien n'est disponible")
    func switchIsOffToday() {
        #expect(CloudSyncConfiguration.containerIdentifier == nil)
        #expect(CloudSyncConfiguration.isAvailable == false)
    }

    @Test("Le mode donne son identifiant et son état")
    func accessors() {
        #expect(CloudSyncMode.localOnly.isICloud == false)
        #expect(CloudSyncMode.localOnly.containerID == nil)
        #expect(CloudSyncMode.iCloud(containerID: "iCloud.test").isICloud)
        #expect(CloudSyncMode.iCloud(containerID: "iCloud.test").containerID == "iCloud.test")
    }
}

@Suite("CloudSyncPreference : opt-in, éteinte par défaut")
struct CloudSyncPreferenceTests {
    private func makeDefaults() -> UserDefaults {
        let name = "triva-k2-prefs-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Éteinte par défaut, clé stable, se rallume et se relit")
    func roundTrip() {
        let defaults = makeDefaults()
        let preference = CloudSyncPreference(defaults: defaults)
        #expect(CloudSyncPreference.key == "sync.icloud.enabled")
        #expect(preference.isEnabled == false)
        preference.isEnabled = true
        #expect(CloudSyncPreference(defaults: defaults).isEnabled)
        #expect(defaults.bool(forKey: "sync.icloud.enabled"))
        preference.isEnabled = false
        #expect(CloudSyncPreference(defaults: defaults).isEnabled == false)
    }
}

@MainActor
@Suite("TrivaModelContainer : base choisie selon le mode")
struct ModelContainerModeTests {
    @Test("Local : cloudKitDatabase .none ; iCloud : .private avec l'identifiant")
    func configurationFollowsMode() {
        let local = TrivaModelContainer.configuration(mode: .localOnly, isStoredInMemoryOnly: true)
        let cloud = TrivaModelContainer.configuration(mode: .iCloud(containerID: "iCloud.test"), isStoredInMemoryOnly: true)
        #expect(String(describing: local.cloudKitDatabase).lowercased().contains("none"))
        #expect(String(describing: cloud.cloudKitDatabase).contains("iCloud.test"))
        #expect(local.name == "TrivaLocalStore")
        #expect(cloud.name == "TrivaLocalStore")
    }

    @Test("Un conteneur en mémoire en mode local s'ouvre toujours (jamais d'iCloud en test)")
    func localInMemoryOpens() throws {
        _ = try TrivaModelContainer.makeInMemory()
    }
}

@Suite("CloudKitAccountStatusProvider : traduction pure de l'état du compte")
struct CloudAccountStateMappingTests {
    @Test("Chaque état CloudKit a son équivalent ; l'indéterminé reste indéterminé")
    func mapping() {
        #expect(CloudKitAccountStatusProvider.state(for: .available) == .available)
        #expect(CloudKitAccountStatusProvider.state(for: .noAccount) == .noAccount)
        #expect(CloudKitAccountStatusProvider.state(for: .restricted) == .restricted)
        #expect(CloudKitAccountStatusProvider.state(for: .temporarilyUnavailable) == .temporarilyUnavailable)
        #expect(CloudKitAccountStatusProvider.state(for: .couldNotDetermine) == .undetermined)
    }

    @Test("Le nom de notification du vrai fournisseur est CKAccountChanged ; construire le fournisseur ne crée aucun conteneur")
    func notificationName() {
        let provider = CloudKitAccountStatusProvider(containerIdentifier: "iCloud.test")
        #expect(provider.changeNotificationName == .CKAccountChanged)
    }
}
