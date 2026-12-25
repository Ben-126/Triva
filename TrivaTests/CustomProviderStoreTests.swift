//
//  CustomProviderStoreTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 05/09/2026.
//

import Testing
import Foundation
@testable import Triva

/// Faux magasin de clés API, pour vérifier que `remove(id:)` nettoie bien le
/// Keychain sans toucher au vrai trousseau de la machine qui exécute les
/// tests.
private final class MockAPIKeyStore: APIKeyStoring, @unchecked Sendable {
    private(set) var deletedAccounts: [String] = []
    var storedKeysByAccount: [String: String] = [:]
    /// Erreur à lever à chaque suppression (Trousseau en panne), `nil` = tout va bien.
    var deleteError: (any Error)?

    func apiKey(account: String) throws -> String? { storedKeysByAccount[account] }

    func save(apiKey: String, account: String) throws {
        storedKeysByAccount[account] = apiKey
    }

    func deleteAPIKey(account: String) throws {
        if let deleteError { throw deleteError }
        deletedAccounts.append(account)
        storedKeysByAccount[account] = nil
    }
}

@MainActor
@Suite("CustomProviderStore")
struct CustomProviderStoreTests {
    /// `UserDefaults` isolé par test, même principe que
    /// `KeychainAPIKeyStoreTests.uniqueService()`.
    private func uniqueDefaults() -> UserDefaults {
        TestDefaults.suite(named: "test.customProviderStore.\(UUID().uuidString)")!
    }

    /// `UserDefaults` isolé par test — jamais `.standard`, pour ne pas
    /// toucher une vraie sélection persistée sur la machine qui exécute les
    /// tests (`remove(id:)` peut l'effacer, voir tests dédiés plus bas).
    private func uniqueSelectionStore() -> CloudProviderSelectionStore {
        CloudProviderSelectionStore(userDefaults: TestDefaults.suite(named: "test.customProviderStore.selection.\(UUID().uuidString)")!)
    }

    @Test("Vide sans données stockées")
    func emptyWithoutStoredData() {
        let store = CustomProviderStore(userDefaults: uniqueDefaults(), selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())
        #expect(store.customPresets.isEmpty)
    }

    @Test("Ajoute un fournisseur personnalisé et le rend disponible immédiatement")
    func addMakesPresetAvailableImmediately() throws {
        let store = CustomProviderStore(userDefaults: uniqueDefaults(), selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())

        let added = try store.add(
            displayName: "Mon LLM maison",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "mon-modele"
        )

        #expect(store.customPresets.contains(added))
        #expect(added.displayName == "Mon LLM maison")
    }

    @Test("Persiste les fournisseurs personnalisés d'une instance à l'autre")
    func addPersistsAcrossInit() throws {
        let defaults = uniqueDefaults()
        let store = CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())
        let added = try store.add(
            displayName: "Mon LLM maison",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "mon-modele"
        )

        let reloaded = CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())

        #expect(reloaded.customPresets.contains(added))
    }

    // MARK: - Adresse sans secret (M5-1)

    /// L'adresse part en clair dans `UserDefaults` : aucune clé ne doit pouvoir s'y cacher.
    nonisolated private static let addressesHoldingSecrets = [
        "https://moi@llm.example.com/v1", "https://moi:mdp@llm.example.com/v1", "https://:mdp@llm.example.com/v1",
        "https://llm.example.com/v1?api_key=cle-de-test", "https://llm.example.com/v1?", "https://llm.example.com/v1#cle-de-test",
        "https://llm.example.com/v1#", "  https://llm.example.com/v1?k=a  ",
    ]

    @Test("Identifiant, mot de passe, paramètres ou ancre : refusés", arguments: addressesHoldingSecrets)
    func addressHoldingSecretsIsRefused(address: String) {
        #expect(throws: CustomProviderStoreError.addressHoldsSecrets) {
            try CustomProviderStore.validatedBaseURL(from: address)
        }
    }

    @Test(
        "Pas une adresse https avec un hôte : refusée",
        arguments: ["", "llm.example.com", "http://llm.example.com/v1", "https://", "https:///v1", "https:llm.example.com", "ftp://llm.example.com"]
    )
    func invalidAddressIsRefused(address: String) {
        #expect(throws: CustomProviderStoreError.invalidAddress) {
            try CustomProviderStore.validatedBaseURL(from: address)
        }
    }

    @Test(
        "Adresses ordinaires : acceptées telles quelles, espaces autour retirées",
        arguments: [
            ("https://llm.example.com/v1", "https://llm.example.com/v1"),
            (" https://llm.example.com:8443/openai/v1/\n", "https://llm.example.com:8443/openai/v1/"),
            ("https://192.168.1.10/v1", "https://192.168.1.10/v1"),
        ]
    )
    func ordinaryAddressIsAccepted(address: String, expected: String) throws {
        #expect(try CustomProviderStore.validatedBaseURL(from: address).absoluteString == expected)
    }

    @Test("Le store refuse lui aussi une adresse à secret, et n'enregistre rien")
    func storeRefusesAddressHoldingSecrets() throws {
        let defaults = uniqueDefaults()
        let store = CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())
        let address = try #require(URL(string: "https://llm.example.com/v1?api_key=cle-de-test"))

        #expect(throws: CustomProviderStoreError.addressHoldsSecrets) {
            try store.add(displayName: "Mon LLM", baseURL: address, model: "m")
        }

        #expect(store.customPresets.isEmpty)
        #expect(defaults.data(forKey: "byok.customProviders") == nil)
    }

    @Test("Message validé par Ben, mot pour mot")
    func secretAddressMessage() {
        #expect(CustomProviderStoreError.addressHoldsSecrets.userFacingMessage
            == "L'adresse ne doit contenir ni clé, ni mot de passe, ni paramètres. Mets ta clé dans le champ prévu.")
    }

    @Test("Supprime un fournisseur personnalisé")
    func removeDeletesEntry() throws {
        let defaults = uniqueDefaults()
        let store = CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore())
        let added = try store.add(
            displayName: "Mon LLM",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "m"
        )

        try store.remove(id: added.id)

        #expect(!store.customPresets.contains(added))
        #expect(CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: MockAPIKeyStore()).customPresets.isEmpty)
    }

    @Test("Supprimer le fournisseur personnalisé actuellement sélectionné efface aussi la sélection")
    func removingSelectedPresetClearsSelection() throws {
        let selectionStore = uniqueSelectionStore()
        let store = CustomProviderStore(userDefaults: uniqueDefaults(), selectionStore: selectionStore, keyStore: MockAPIKeyStore())
        let added = try store.add(
            displayName: "Mon LLM",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "m"
        )
        selectionStore.selection = CloudProviderSelection(providerID: added.id, model: "m")

        try store.remove(id: added.id)

        #expect(selectionStore.selection == nil)
    }

    @Test("Supprimer un fournisseur personnalisé efface aussi sa clé API du Keychain")
    func removeDeletesKeychainEntry() throws {
        let keyStore = MockAPIKeyStore()
        let store = CustomProviderStore(
            userDefaults: uniqueDefaults(),
            selectionStore: uniqueSelectionStore(),
            keyStore: keyStore
        )
        let added = try store.add(
            displayName: "Mon LLM",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "m"
        )
        try? keyStore.save(apiKey: "secret", account: added.id)

        try store.remove(id: added.id)

        #expect(keyStore.deletedAccounts == [added.id])
        #expect(try keyStore.apiKey(account: added.id) == nil)
    }

    @Test("Supprimer un fournisseur personnalisé non sélectionné laisse la sélection intacte")
    func removingOtherPresetKeepsSelection() throws {
        let selectionStore = uniqueSelectionStore()
        let store = CustomProviderStore(userDefaults: uniqueDefaults(), selectionStore: selectionStore, keyStore: MockAPIKeyStore())
        let added = try store.add(
            displayName: "Mon LLM",
            baseURL: URL(string: "https://llm.example.com/v1")!,
            model: "m"
        )
        selectionStore.selection = CloudProviderSelection(providerID: "claude", model: "claude-sonnet-5")

        try store.remove(id: added.id)

        #expect(selectionStore.selection == CloudProviderSelection(providerID: "claude", model: "claude-sonnet-5"))
    }

    // MARK: - Échec du Trousseau (K5)

    @Test("Le Trousseau refuse de supprimer la clé : l'erreur remonte, le fournisseur et la sélection restent en place")
    func failedKeyDeletionKeepsTheProviderAndTheSelection() throws {
        let keyStore = MockAPIKeyStore()
        keyStore.deleteError = KeychainAPIKeyStoreError.unexpectedStatus(-25293)
        let selectionStore = uniqueSelectionStore()
        let defaults = uniqueDefaults()
        let store = CustomProviderStore(userDefaults: defaults, selectionStore: selectionStore, keyStore: keyStore)
        let added = try store.add(displayName: "Mon LLM", baseURL: URL(string: "https://llm.example.com/v1")!, model: "m")
        let selection = CloudProviderSelection(providerID: added.id, model: "m")
        selectionStore.selection = selection
        try keyStore.save(apiKey: "secret", account: added.id)

        #expect(throws: CustomProviderStoreError.keyNotDeleted) {
            try store.remove(id: added.id)
        }

        #expect(store.customPresets == [added])
        #expect(selectionStore.selection == selection)
        #expect(try keyStore.apiKey(account: added.id) == "secret")
        // Rien n'a été persisté non plus : au prochain lancement, le fournisseur est toujours là.
        #expect(CustomProviderStore(userDefaults: defaults, selectionStore: uniqueSelectionStore(), keyStore: keyStore)
            .customPresets == [added])
    }

    @Test("Une fois le Trousseau rétabli, la même suppression réussit")
    func retryingAfterAKeychainFailureSucceeds() throws {
        let keyStore = MockAPIKeyStore()
        keyStore.deleteError = KeychainAPIKeyStoreError.unexpectedStatus(-25293)
        let store = CustomProviderStore(userDefaults: uniqueDefaults(), selectionStore: uniqueSelectionStore(), keyStore: keyStore)
        let added = try store.add(displayName: "Mon LLM", baseURL: URL(string: "https://llm.example.com/v1")!, model: "m")
        #expect(throws: CustomProviderStoreError.keyNotDeleted) { try store.remove(id: added.id) }

        keyStore.deleteError = nil
        try store.remove(id: added.id)

        #expect(store.customPresets.isEmpty)
    }
}
