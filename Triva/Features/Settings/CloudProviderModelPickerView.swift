//
//  CloudProviderModelPickerView.swift
//  Triva
//
//  Created by ben podrojsky on 06/09/2026.
//

import SwiftUI

/// Écran de choix du fournisseur cloud BYOK actif et de son modèle (0.6
/// élargi — sélection de fournisseur/modèle), parmi les fournisseurs pour
/// lesquels une clé API est déjà enregistrée (voir `BYOKProvidersView` pour
/// la configuration des clés elles-mêmes, un écran distinct). Réutilisable
/// de façon autonome, comme `AIEngineSelectionView` (0.3) — l'écran Réglages
/// qui l'accueillera reste le scope de 1.15. Ne construit aucun pipeline de
/// recherche/génération (0.7, hors scope ici) : seule la sélection est
/// persistée, via `CloudProviderModelPickerViewModel`.
struct CloudProviderModelPickerView: View {
    @State private var viewModel: CloudProviderModelPickerViewModel
    @State private var customModelText: String = ""

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Largeur de contenu plafonnée hors `compact` (iPad plein écran, Split
    /// View large, Stage Manager, Mac — où la size class vaut `nil`) : même
    /// principe que `BYOKProvidersView.contentMaxWidth`, pour que les cartes
    /// et le menu des modèles ne s'étirent pas bord à bord.
    private var contentMaxWidth: CGFloat? {
        horizontalSizeClass == .compact ? nil : 640
    }

    /// Ouvre les clés API depuis l'état « aucune clé » ; `nil` dans les aperçus, où le bouton
    /// n'apparaît pas.
    private let onOpenAPIKeys: (() -> Void)?

    init(
        viewModel: CloudProviderModelPickerViewModel = CloudProviderModelPickerViewModel(),
        onOpenAPIKeys: (() -> Void)? = nil
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpenAPIKeys = onOpenAPIKeys
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                header

                if !viewModel.hasLoadedProviders {
                    // Lecture du Trousseau en cours (hors main actor) : ni liste
                    // ni « aucune clé », qui serait faux pendant ce court instant.
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if viewModel.configuredProviders.isEmpty {
                    emptyState
                } else {
                    GlassEffectContainer(spacing: 12) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(viewModel.configuredProviders) { provider in
                                providerCard(provider)
                            }
                        }
                    }

                    if let selectedProviderID = viewModel.selectedConfiguredProviderID {
                        modelSection(for: selectedProviderID)
                    }

                    Text(CloudWebSearchCostNotice.sentence)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    PaidKeyNoticeText()
                }
            }
            .frame(maxWidth: contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .task { await viewModel.loadConfiguredProviders() }
    }

    /// Le titre est celui de la barre de navigation (`CloudModelPickerScreen`) : ici, seulement la
    /// phrase qui explique la liste.
    private var header: some View {
        Text(
            "Seuls les fournisseurs dont la clé est enregistrée apparaissent ici.",
            comment: "Phrase d'introduction de l'écran de choix du fournisseur d'IA. « clé » = clé API personnelle."
        )
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    /// Impasse évitée : sans clé, la seule suite est l'écran des clés API, donc un bouton y mène
    /// (finding Q3 n°21, HIG writing.md : « provide a direct link or button, rather than trying to
    /// describe its location »).
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "Configure au moins une clé API pour choisir un fournisseur.",
                comment: "Message affiché quand aucune clé API n'est enregistrée. « clé API » = clé personnelle chez un fournisseur d'IA. Tutoiement voulu."
            )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let onOpenAPIKeys {
                Button(action: onOpenAPIKeys) {
                    Text("Ajouter une clé API", comment: "Bouton qui ouvre l'écran des clés API. « clé API » = clé personnelle chez un fournisseur d'IA.")
                }
                .buttonStyle(.glassProminent)
                    .accessibilityIdentifier("cloudPicker.addKey")
            }
        }
    }

    @ViewBuilder
    private func providerCard(_ provider: ConfiguredCloudProvider) -> some View {
        let isSelected = provider.id == viewModel.selectedProviderID

        Button {
            viewModel.selectProvider(id: provider.id)
        } label: {
            HStack {
                Text(provider.displayName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(
                isSelected ? .regular.tint(.accentColor.opacity(0.12)) : .regular,
                in: .rect(cornerRadius: 20)
            )
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func modelSection(for providerID: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MODÈLE", comment: "Intitulé de section en majuscules, au-dessus du choix du modèle d'IA du fournisseur. Garder les majuscules.")
                .font(.system(size: 11, weight: .medium))
                .tracking(1.5)
                .foregroundStyle(.tertiary)

            // Saisie manuelle UNIQUEMENT quand la liste ne peut pas être
            // obtenue (voir `showsManualModelEntry`) ; sinon le menu.
            if viewModel.showsManualModelEntry {
                customModelField
            } else {
                modelMenu
            }

            modelListStatus
        }
        .task(id: providerID) { await viewModel.loadModels() }
        .onChange(of: viewModel.showsManualModelEntry, initial: true) { _, showsField in
            if showsField { customModelText = viewModel.selectedModel ?? "" }
        }
    }

    /// Menu natif de tous les modèles récupérés chez le fournisseur.
    private var modelMenu: some View {
        Picker(
            selection: Binding(
                get: { viewModel.selectedModel ?? "" },
                set: { viewModel.updateModel(to: $0) }
            )
        ) {
            ForEach(viewModel.modelMenuOptions) { option in
                Text(option.displayName)
                    .tag(option.id)
            }
        } label: {
            Text("Modèle", comment: "Libellé du menu qui liste les modèles d'IA d'un fournisseur (ex. GPT, Claude).")
        }
        .pickerStyle(.menu)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
    }

    @ViewBuilder
    private var modelListStatus: some View {
        switch viewModel.modelListState {
        case .idle, .loaded:
            EmptyView()
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Chargement des modèles…", comment: "Message pendant le chargement de la liste des modèles d'IA d'un fournisseur.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        case .noKey:
            statusText(String(
                localized: "Aucune clé lisible pour ce fournisseur : la liste des modèles ne peut pas être chargée. Saisis le nom exact du modèle.",
                comment: "Message quand la clé API du fournisseur ne peut pas être lue : la liste des modèles d'IA est indisponible. Tutoiement voulu."
            ))
        case .unavailable(let message):
            statusText(message)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                statusText(message)
                Button {
                    Task { await viewModel.loadModels(forceRefresh: true) }
                } label: {
                    Text("Réessayer", comment: "Bouton qui relance une action ou une lecture qui vient d'échouer : liste des modèles d'IA, recherche d'images ou de vidéos, liste de la Bibliothèque ou des Favoris, détail d'un favori, question restée sans réponse. Verbe à l'infinitif.")
                }
                .buttonStyle(.glass)
            }
        }
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var customModelField: some View {
        TextField(
            "Nom du modèle",
            text: Binding(
                get: { customModelText },
                set: { newValue in
                    customModelText = newValue
                    viewModel.updateModel(to: newValue)
                }
            )
        )
        .autocorrectionDisabled()
        .padding(16)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
    }
}

/// Construit l'écran avec des clés factices et un faux réseau : les previews
/// ne doivent jamais appeler un vrai fournisseur.
@MainActor
private func previewPicker(suiteName: String) -> CloudProviderModelPickerView {
    struct PreviewAPIKeyStore: APIKeyStoring {
        func apiKey(account: String) throws -> String? {
            ["claude": "sk-demo", "groq": "sk-demo", "mistral": "sk-demo"][account]
        }
        func save(apiKey: String, account: String) throws {}
        func deleteAPIKey(account: String) throws {}
    }

    struct PreviewRequester: HTTPDataRequesting {
        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            let body = #"{"data":[{"id":"llama-3.3-70b-versatile"},{"id":"llama-3.1-8b-instant"}]}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        }
    }

    let selectionStore = CloudProviderSelectionStore(userDefaults: UserDefaults(suiteName: suiteName)!)
    selectionStore.selection = CloudProviderSelection(providerID: "groq", model: "llama-3.3-70b-versatile")
    return CloudProviderModelPickerView(
        viewModel: CloudProviderModelPickerViewModel(
            keyStore: PreviewAPIKeyStore(),
            customPresets: [],
            selectionStore: selectionStore,
            modelListService: CloudModelListService(requester: PreviewRequester(), cache: CloudModelListCache())
        )
    )
}

#Preview("iPhone") {
    previewPicker(suiteName: "preview.cloudProviderModelPicker")
}

#Preview("iPad paysage", traits: .fixedLayout(width: 1180, height: 820)) {
    previewPicker(suiteName: "preview.cloudProviderModelPicker.ipad")
        .environment(\.horizontalSizeClass, .regular)
}
