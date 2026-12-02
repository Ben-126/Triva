//
//  BYOKProvidersView.swift
//  Triva
//
//  Created by ben podrojsky on 05/09/2026.
//

import SwiftUI

/// Écran listant tous les fournisseurs BYOK disponibles (0.6 élargi) :
/// Claude (chemin dédié `ClaudeForFoundationModels`, voir `CloudBYOKProvider`),
/// le catalogue générique compatible OpenAI (`CloudProviderCatalog` — Groq,
/// OpenRouter, Mistral, DeepSeek, etc.) et les entrées "Personnalisé" de
/// l'utilisateur (`CustomProviderStore`). Chaque ligne pousse
/// `ProviderAPIKeyEntryView` pour le fournisseur choisi. Réutilisable de
/// façon autonome, comme `AIEngineSelectionView` (0.3) — l'écran Réglages
/// qui l'accueillera reste le scope de 1.15.
struct BYOKProvidersView: View {
    private static let claudeProviderID = CloudBYOKProviderKind.claude.rawValue

    @State private var customStore: CustomProviderStore
    /// Sélection fournisseur/modèle PARTAGÉE par toute l'app
    /// (`TrivaSharedStores.cloudSelection`), transmise à chaque
    /// `APIKeysViewModel`. Avant, chacun construisait son propre
    /// `CloudProviderSelectionStore()` : supprimer la clé du fournisseur actif
    /// effaçait la sélection de ce store jetable, pendant que celui de l'app —
    /// lu par la Recherche et par les autres fenêtres, qui ne relisent
    /// `UserDefaults` qu'à leur construction — gardait une sélection
    /// orpheline, sans clé pour la résoudre. Pas d'`@State` : la vue ne le
    /// possède pas, elle le transmet.
    private let selectionStore: CloudProviderSelectionStore
    /// Accords d'envoi aux fournisseurs cloud (mission C2), partagés par toute l'app.
    private let consentStore: CloudAIConsentStore
    @State private var isAddingCustomProvider = false
    /// Un seul `APIKeysViewModel` par fournisseur, construit paresseusement et
    /// réutilisé pour la ligne ET la destination du `NavigationLink` — sinon
    /// chaque évaluation de `body` reconstruit tous les view models (lecture
    /// Keychain + UserDefaults synchrones sur le main actor à chaque ligne).
    @State private var viewModels: [String: APIKeysViewModel] = [:]
    /// Fournisseur « Personnalisé » dont la suppression attend confirmation (nil = aucune).
    @State private var pendingDeletion: CloudProviderPreset?
    /// Suppression refusée par le Trousseau (nil = aucune alerte).
    @State private var deletionErrorMessage: String?

    /// Plus de valeurs par défaut : chacune créait un store de plus, invisible
    /// du reste de l'app (le bug ci-dessus en est la forme exacte). Les deux
    /// viennent de `TrivaSharedStores`, via `SettingsView`.
    /// Fourni quand l'écran est présenté en feuille : un bouton « Fermer » apparaît alors dans la
    /// barre. Sans lui, seul un geste fermait la feuille sur iPhone et iPad, sans que rien ne
    /// l'indique (finding Q3 n°22 et Q2 point 16) ; sur Mac, il remplace la barre du bas.
    private let onClose: (() -> Void)?

    init(
        customStore: CustomProviderStore,
        selectionStore: CloudProviderSelectionStore,
        consentStore: CloudAIConsentStore,
        onClose: (() -> Void)? = nil
    ) {
        self.consentStore = consentStore
        _customStore = State(initialValue: customStore)
        self.selectionStore = selectionStore
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            // `Form` groupé et non des cartes de verre : treize lignes de verre côte à côte, alors
            // que Réglages, Clés de recherche et Instances SearXNG sont des formulaires, faisaient
            // deux langages dans la même rubrique (finding Q3 n°11, DESIGN.md : « Ne pas mettre du
            // verre partout »). Le verre reste pour les cartes qu'on choisit (moteur, modèle).
            Form {
                Section {
                    if let claudeViewModel = viewModels[Self.claudeProviderID] {
                        row(providerID: Self.claudeProviderID, displayName: "Claude", viewModel: claudeViewModel)
                    }

                    ForEach(CloudProviderCatalog.presets) { preset in
                        if let viewModel = viewModels[preset.id] {
                            row(providerID: preset.id, displayName: preset.displayName, viewModel: viewModel)
                        }
                    }

                    ForEach(customStore.customPresets) { preset in
                        if let viewModel = viewModels[preset.id] {
                            customRow(preset, viewModel: viewModel)
                        }
                    }
                } footer: {
                    header
                }

                Section {
                    addCustomProviderButton
                }
            }
            .formStyle(.grouped)
            .navigationTitle(Text("Clés API", comment: "Titre de l'écran qui liste les fournisseurs d'IA en ligne dont l'utilisateur peut enregistrer une clé API personnelle."))
            .macSheetTitleBar(String(localized: "Clés API", comment: "Titre de l'écran qui liste les fournisseurs d'IA en ligne dont l'utilisateur peut enregistrer une clé API personnelle."))
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .cancellationAction) {
                        // Explicite : le libellé du système sortirait en anglais. Échap ferme sur Mac.
                        Button(action: onClose) {
                            Text("Fermer", comment: "Bouton qui ferme un écran ou une feuille sans rien modifier : écran des clés API, feuille de choix du modèle local (Mac), visionneuse d'images, feuille ouverte. Verbe à l'infinitif.")
                        }
                        .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("apiKeys.close")
                    }
                }
            }
            .sheet(isPresented: $isAddingCustomProvider) {
                AddCustomProviderView(customStore: customStore)
            }
            .confirmationDialog(
                Self.deletionTitle(for: pendingDeletion),
                isPresented: isConfirmingDeletion,
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { preset in
                Button(role: .destructive) { confirmDeletion(of: preset) } label: {
                    Text("Supprimer", comment: "Action qui supprime définitivement un élément. Usages : conversation de la Bibliothèque (balayage, menu contextuel, bouton rouge de la confirmation), modèle d'IA local téléchargé (balayage, menu contextuel, confirmation), clé API enregistrée pour un fournisseur d'IA, fournisseur d'IA personnalisé et sa clé API. Verbe à l'infinitif.")
                }
                // Explicite : celui que le système ajouterait sortirait en anglais.
                Button(role: .cancel) {} label: {
                    Text("Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif.")
                }
            } message: { preset in
                Text(Self.deletionMessage(isActive: Self.isActive(preset, selection: selectionStore.selection)))
            }
            .alert(
                Text("Suppression impossible", comment: "Titre d'une alerte : le fournisseur personnalisé n'a pas pu être supprimé (clé API toujours dans le Trousseau)."),
                isPresented: Binding(
                    get: { deletionErrorMessage != nil },
                    set: { if !$0 { deletionErrorMessage = nil } }
                )
            ) {
                Button(role: .cancel) {} label: {
                    Text("OK", comment: "Bouton qui ferme un message ou une alerte d'erreur : écran des instances SearXNG, suppression d'un modèle d'IA local, autres alertes d'erreur.")
                }
            } message: {
                Text(deletionErrorMessage ?? "")
            }
            .onAppear(perform: ensureViewModels)
            .onChange(of: customStore.customPresets) { _, _ in ensureViewModels() }
        }
    }

    /// Construit le `APIKeysViewModel` de chaque fournisseur pas encore en
    /// cache — jamais deux fois le même, y compris quand `customStore.customPresets`
    /// grandit après l'ajout d'un fournisseur personnalisé.
    private func ensureViewModels() {
        if viewModels[Self.claudeProviderID] == nil {
            viewModels[Self.claudeProviderID] = Self.makeClaudeViewModel(selectionStore: selectionStore)
        }
        for preset in CloudProviderCatalog.presets where viewModels[preset.id] == nil {
            viewModels[preset.id] = Self.makeViewModel(for: preset, selectionStore: selectionStore)
        }
        for preset in customStore.customPresets where viewModels[preset.id] == nil {
            viewModels[preset.id] = Self.makeViewModel(for: preset, selectionStore: selectionStore)
        }
    }

    /// `APIKeysViewModel` de Claude (validateur et compte par défaut), branché
    /// sur la sélection partagée. Statique et interne pour que les tests
    /// vérifient le branchement sans interface ni vrai trousseau.
    static func makeClaudeViewModel(
        selectionStore: CloudProviderSelectionStore,
        keyStore: any APIKeyStoring = KeychainAPIKeyStore()
    ) -> APIKeysViewModel {
        APIKeysViewModel(
            keyStore: keyStore,
            validator: ModelListAPIKeyValidator(
                providerID: CloudProviderSelectionResolver.claudeProviderID,
                source: .anthropic,
                fallback: ClaudeAPIKeyValidator()
            ),
            selectionStore: selectionStore
        )
    }

    /// `APIKeysViewModel` d'un fournisseur compatible OpenAI (catalogue ou
    /// personnalisé), branché sur la sélection partagée. Même raison d'être
    /// statique que `makeClaudeViewModel`.
    static func makeViewModel(
        for preset: CloudProviderPreset,
        selectionStore: CloudProviderSelectionStore,
        keyStore: any APIKeyStoring = KeychainAPIKeyStore()
    ) -> APIKeysViewModel {
        APIKeysViewModel(
            keyStore: keyStore,
            validator: makeValidator(for: preset),
            account: preset.id,
            selectionStore: selectionStore
        )
    }

    /// Validateur d'un fournisseur compatible OpenAI : la liste de ses modèles prouve que la clé est
    /// acceptée sans dépendre d'un nom de modèle (`ModelListAPIKeyValidator`) ; la génération avec
    /// `defaultModel` ne sert que de repli quand le fournisseur ne publie pas de liste.
    static func makeValidator(for preset: CloudProviderPreset) -> any APIKeyValidating {
        let fallback = OpenAICompatibleAPIKeyValidator(baseURL: preset.baseURL, model: preset.defaultModel)
        guard let source = CloudModelListService.source(forProviderID: preset.id, customPresets: [preset]) else {
            return fallback
        }
        return ModelListAPIKeyValidator(providerID: preset.id, source: source, fallback: fallback)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Chaque clé reste dans le Trousseau de cet appareil, envoyée uniquement à son fournisseur.", comment: "LÉGAL — Information sur les clés API : stockées dans le Trousseau (Keychain d'Apple) de l'appareil, envoyées seulement au fournisseur d'IA choisi. « clé » = clé API personnelle.")
            // Même texte, même constante que l'accueil (`PaidKeyNotice`).
            Text(PaidKeyNotice.text)
                .accessibilityIdentifier("legal.paidKeyNotice")
        }
    }

    private var addCustomProviderButton: some View {
        Button {
            isAddingCustomProvider = true
        } label: {
            Label {
                Text("Fournisseur personnalisé", comment: "Fournisseur d'IA qui n'est pas dans la liste : « personnalisé » = ajouté par l'utilisateur. Sert de bouton qui ouvre le formulaire d'ajout et de titre de la feuille d'ajout.")
            } icon: {
                Image(systemName: "plus")
            }
        }
        .accessibilityIdentifier("apiKeys.addCustomProvider")
    }

    /// Ligne d'un fournisseur « Personnalisé » : seule à pouvoir être retirée, les autres
    /// viennent du catalogue. Glisser (iPhone, iPad), menu contextuel (tous, dont le clic droit
    /// sur Mac) et touche Supprimer (Mac) mènent à la même confirmation. Pas de `.onDelete` : il
    /// retire la ligne AVANT qu'on puisse confirmer, alors que la clé API part avec elle.
    private func customRow(_ preset: CloudProviderPreset, viewModel: APIKeysViewModel) -> some View {
        let base = row(providerID: preset.id, displayName: preset.displayName, viewModel: viewModel)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                deleteButton(for: preset)
            }
            .contextMenu {
                deleteButton(for: preset)
            }
            .accessibilityIdentifier("apiKeys.customRow")
        #if os(macOS)
        // `onDeleteCommand` n'existe que sur Mac (indisponible sur iOS et iPadOS).
        return base.onDeleteCommand { pendingDeletion = preset }
        #else
        return base
        #endif
    }

    private func deleteButton(for preset: CloudProviderPreset) -> some View {
        Button(role: .destructive) {
            pendingDeletion = preset
        } label: {
            Label {
                Text("Supprimer", comment: "Action qui supprime définitivement un élément. Usages : conversation de la Bibliothèque (balayage, menu contextuel, bouton rouge de la confirmation), modèle d'IA local téléchargé (balayage, menu contextuel, confirmation), clé API enregistrée pour un fournisseur d'IA, fournisseur d'IA personnalisé et sa clé API. Verbe à l'infinitif.")
            } icon: {
                Image(systemName: "trash")
            }
        }
        .accessibilityIdentifier("apiKeys.customDelete")
    }

    private var isConfirmingDeletion: Binding<Bool> {
        Binding(
            get: { pendingDeletion != nil },
            set: { isPresented in
                if !isPresented { pendingDeletion = nil }
            }
        )
    }

    private func confirmDeletion(of preset: CloudProviderPreset) {
        do {
            try Self.removeCustomProvider(preset, from: customStore, viewModels: &viewModels)
            // Fournisseur disparu : son accord n'a plus d'objet.
            consentStore.revoke(providerID: preset.id)
        } catch {
            deletionErrorMessage = (error as? CustomProviderStoreError)?.userFacingMessage
                ?? CustomProviderStoreError.keyNotDeleted.userFacingMessage
        }
    }

    /// Retire le fournisseur (clé Keychain et sélection active comprises, voir
    /// `CustomProviderStore.remove(id:)`) et oublie son `APIKeysViewModel`. Statique pour que les
    /// tests vérifient le branchement sans interface. Si le Trousseau refuse de
    /// supprimer la clé, l'erreur remonte et RIEN n'est oublié : le fournisseur
    /// reste dans la liste, avec son `APIKeysViewModel`.
    static func removeCustomProvider(
        _ preset: CloudProviderPreset,
        from store: CustomProviderStore,
        viewModels: inout [String: APIKeysViewModel]
    ) throws {
        try store.remove(id: preset.id)
        viewModels[preset.id] = nil
    }

    /// Le fournisseur est-il celui dont la clé sert en ce moment (sélection cloud partagée) ?
    static func isActive(_ preset: CloudProviderPreset, selection: CloudProviderSelection?) -> Bool {
        selection?.providerID == preset.id
    }

    static func deletionTitle(for preset: CloudProviderPreset?) -> String {
        guard let name = preset?.displayName else {
            return String(
                localized: "Supprimer ce fournisseur\u{00A0}?",
                comment: "Titre de la confirmation de suppression d'un fournisseur d'IA personnalisé, quand son nom est inconnu."
            )
        }
        return String(
            localized: "Supprimer \(name)\u{00A0}?",
            comment: "Titre d'une confirmation de suppression ; %@ = nom de l'élément. Deux usages : un fournisseur d'IA personnalisé (nom du fournisseur) et un modèle d'IA local téléchargé (nom du modèle, par exemple « Qwen3 4B »)."
        )
    }

    static func deletionMessage(isActive: Bool) -> String {
        guard isActive else {
            return String(
                localized: "Le fournisseur et sa clé API seront effacés de cet appareil.",
                comment: "Message de la confirmation de suppression d'un fournisseur d'IA personnalisé. « clé API » = clé personnelle chez le fournisseur."
            )
        }
        return String(
            localized: "Le fournisseur et sa clé API seront effacés de cet appareil. Il est utilisé en ce moment : tu devras en choisir un autre.",
            comment: "Message de la confirmation de suppression d'un fournisseur d'IA personnalisé qui est actuellement choisi. « clé API » = clé personnelle chez le fournisseur. Tutoiement voulu."
        )
    }

    private func row(providerID: String, displayName: String, viewModel: APIKeysViewModel) -> some View {
        NavigationLink {
            ProviderAPIKeyEntryView(
                providerDisplayName: displayName,
                viewModel: viewModel,
                providerID: providerID,
                consentStore: consentStore
            )
        } label: {
            LabeledContent(displayName, value: configuredStatus(for: viewModel))
        }
        // Sans cela, le bouton de la ligne n'avait aucun libellé propre (audit d'accessibilité, mission V3) :
        // VoiceOver lit « Claude, Configuré ».
        .accessibilityLabel(displayName)
        .accessibilityValue(configuredStatus(for: viewModel))
    }

    /// « Configuré » quand une clé est enregistrée pour ce fournisseur, rien sinon.
    private func configuredStatus(for viewModel: APIKeysViewModel) -> String {
        guard viewModel.hasStoredKey else { return "" }
        return String(
            localized: "Configuré",
            comment: "Valeur de la ligne d'un fournisseur d'IA : une clé API est déjà enregistrée pour lui."
        )
    }
}

#Preview {
    // Stores des aperçus (domaine `UserDefaults` dédié), jamais ceux de l'app.
    let stores = TrivaSharedStores.preview()
    BYOKProvidersView(
        customStore: stores.customProviders,
        selectionStore: stores.cloudSelection,
        consentStore: stores.cloudConsent
    )
}
