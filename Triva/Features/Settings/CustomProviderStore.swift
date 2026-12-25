//
//  CustomProviderStore.swift
//  Triva
//
//  Created by ben podrojsky on 05/09/2026.
//

import Foundation

nonisolated enum CustomProviderStoreError: Error, Sendable, Equatable {
    /// La clé n'a pas pu être retirée du Trousseau. Le fournisseur est alors
    /// CONSERVÉ : le retirer quand même laisserait une clé orpheline dans le
    /// Trousseau, sans plus aucun moyen de l'atteindre depuis l'app.
    case keyNotDeleted
    /// L'adresse n'est pas une adresse https avec un hôte.
    case invalidAddress
    /// L'adresse contient un identifiant, un mot de passe, des paramètres ou une ancre.
    case addressHoldsSecrets

    /// Message court pour l'écran. Validés par Ben : 2026-11-18, 2026-12-25 pour `addressHoldsSecrets`.
    var userFacingMessage: String {
        switch self {
        case .invalidAddress:
            String(
                localized: "URL invalide. Utilisez une adresse https://.",
                comment: "Erreur du formulaire d'ajout d'un fournisseur : l'adresse saisie n'est pas une URL https. « https:// » ne se traduit pas."
            )
        case .addressHoldsSecrets:
            String(
                localized: "L'adresse ne doit contenir ni clé, ni mot de passe, ni paramètres. Mets ta clé dans le champ prévu.",
                comment: "Erreur du formulaire d'ajout d'un fournisseur d'IA : l'adresse saisie contient un identifiant, un mot de passe ou des paramètres. La clé API se saisit ensuite dans son propre champ. Tutoiement voulu."
            )
        case .keyNotDeleted:
            String(
                localized: "La clé n'a pas pu être supprimée du Trousseau, le fournisseur est conservé. Réessaie.",
                comment: "Erreur : la clé API d'un fournisseur d'IA personnalisé n'a pas pu être supprimée du Trousseau (Keychain d'Apple), donc le fournisseur reste dans la liste. Tutoiement voulu."
            )
        }
    }
}

/// Persiste les fournisseurs BYOK "personnalisés" créés par l'utilisateur
/// (0.6 élargi, en complément du catalogue générique `CloudProviderCatalog`)
/// — uniquement les métadonnées non sensibles (nom, URL de base, modèle). La
/// clé API elle-même reste exclusivement dans le Keychain (`KeychainAPIKeyStore`,
/// account = `id` du preset), jamais ici, conformément à la règle BYOK du
/// projet. Même pattern de persistance que `AIEngineSettingsStore` (0.3).
@Observable
final class CustomProviderStore {
    private static let storageKey = "byok.customProviders"
    private let userDefaults: UserDefaults
    private let selectionStore: CloudProviderSelectionStore
    private let keyStore: any APIKeyStoring

    private(set) var customPresets: [CloudProviderPreset] = []

    init(
        userDefaults: UserDefaults = .standard,
        selectionStore: CloudProviderSelectionStore = CloudProviderSelectionStore(),
        keyStore: any APIKeyStoring = KeychainAPIKeyStore()
    ) {
        self.userDefaults = userDefaults
        self.selectionStore = selectionStore
        self.keyStore = keyStore
        load()
    }

    /// Adresse de base utilisable : https, un hôte, et rien qui puisse porter un secret (identifiant, mot de passe,
    /// paramètres, ancre, même vides). Elle est enregistrée EN CLAIR dans `UserDefaults`, hors du Trousseau (M5-1).
    nonisolated static func validatedBaseURL(from text: String) throws(CustomProviderStoreError) -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed), components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty, let url = components.url
        else { throw .invalidAddress }
        guard components.user == nil, components.password == nil, components.query == nil, components.fragment == nil
        else { throw .addressHoldsSecrets }
        return url
    }

    /// L'adresse est revalidée ici : tout ce que le store enregistre est passé par `validatedBaseURL`.
    @discardableResult
    func add(displayName: String, baseURL: URL, model: String) throws -> CloudProviderPreset {
        let validatedURL = try Self.validatedBaseURL(from: baseURL.absoluteString)
        let preset = CloudProviderPreset(
            id: "custom:\(UUID().uuidString)",
            displayName: displayName,
            baseURL: validatedURL,
            defaultModel: model
        )
        customPresets.append(preset)
        persist()
        return preset
    }

    /// Supprime le fournisseur personnalisé `id`. S'il était le fournisseur
    /// BYOK actuellement sélectionné (`CloudProviderSelectionStore`), la
    /// sélection est aussi effacée — sinon elle resterait orpheline
    /// indéfiniment, sans preset pour la résoudre. La clé API associée
    /// (compte Keychain = `id`, voir `OpenAICompatibleProvider.init(preset:)`)
    /// est aussi supprimée, sinon elle resterait dans le Keychain sans plus
    /// aucun moyen de l'atteindre depuis l'app.
    ///
    /// La clé part EN PREMIER : si le Trousseau refuse, rien d'autre ne change
    /// (fournisseur et sélection conservés) et `CustomProviderStoreError` remonte
    /// jusqu'à l'écran, qui peut proposer de réessayer.
    func remove(id: String) throws {
        do {
            try keyStore.deleteAPIKey(account: id)
        } catch {
            throw CustomProviderStoreError.keyNotDeleted
        }
        customPresets.removeAll { $0.id == id }
        persist()

        if selectionStore.selection?.providerID == id {
            selectionStore.selection = nil
        }
    }

    private func load() {
        guard let data = userDefaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([CloudProviderPreset].self, from: data) else {
            return
        }
        customPresets = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(customPresets) else { return }
        userDefaults.set(data, forKey: Self.storageKey)
    }
}
