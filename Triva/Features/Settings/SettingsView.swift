//
//  SettingsView.swift
//  Triva
//
//  Created by ben podrojsky on 16/09/2026.
//

import SwiftUI

/// Écran Réglages (1.15) : le moteur IA actif et son changement, les clés API
/// BYOK et le choix fournisseur/modèle, les clés de recherche personnelles et
/// — page à part, ligne « Avancé » (`AdvancedSettingsView`) — la liste
/// d'instances SearXNG, l'espace occupé par les modèles MLX.
///
/// Composants système (`Form`, lignes de navigation) plutôt que du verre :
/// c'est l'écran où l'app doit ressembler au reste du système. Seule
/// exception, le badge moteur IA, identique à celui de l'écran de recherche
/// (DESIGN.md : un badge, c'est du verre teinté) — c'est le même élément, il
/// doit se reconnaître d'un écran à l'autre.
///
/// RÉUTILISATION, SANS RÉÉCRITURE, des écrans de 0.3 et 0.6 :
/// - `BYOKProvidersView` est présentée en FEUILLE et non poussée : elle
///   enveloppe son contenu dans son propre `NavigationStack`, et une pile
///   poussée dans une autre pile donne une double barre et des liens cassés.
///   Sur iPhone/iPad, la poignée signale le geste de fermeture ; sur Mac, où
///   une feuille sans bouton enfermerait l'utilisateur et où une barre
///   d'outils ajoutée de l'extérieur n'atteindrait pas sa pile interne, une
///   barre « Fermer » est ajoutée sous la feuille.
/// - `CloudProviderModelPickerView` est poussée, son view model construit
///   à l'affichage seulement (voir `CloudModelPickerScreen`).
/// - `AIEngineSelectionView` est présentée en feuille, enveloppée d'une pile
///   qui lui ajoute le bouton « Annuler » qu'elle n'a pas (écran conçu pour
///   l'accueil, où l'on ne peut pas renoncer).
///
/// La pile de navigation peut être INJECTÉE (`navigationPath`) : le chat ouvre
/// ainsi directement l'écran des clés de recherche
/// (`TrivaRootCoordinator.showSearchKeys()`). Sans injection, la pile est
/// locale : fenêtre Réglages macOS, qui n'appartient à aucune fenêtre
/// principale, et aperçus.
///
/// Les stores sont INJECTÉS : `TrivaApp` les crée une seule fois et les
/// partage entre fenêtres (macOS). Les valeurs par défaut ne servent qu'aux
/// previews et à l'appel autonome `SettingsView()` de `TrivaRootShell` tant
/// que l'intégration n'est pas faite.
struct SettingsView: View {
    /// Moteur IA réellement actif. `nil` tant que l'intégration ne le fournit
    /// pas : la section « Moteur IA » est alors masquée plutôt que remplie
    /// par une supposition — le badge doit dire la VÉRITÉ (DESIGN.md), et
    /// relire soi-même un `AIEngineSettingsStore` ne suffirait pas : la racine
    /// observe sa propre instance, un changement fait ici ne l'atteindrait pas.
    let selectedEngine: AIEngineOption?
    /// Applique un nouveau moteur (à brancher sur
    /// `AIEngineSettingsStore.selectedOption` de la racine). Appelé seulement
    /// pour un moteur DIFFÉRENT, après la fermeture de la feuille de choix :
    /// la racine reconstruit alors toute la coquille (`.id(selected)` dans
    /// `TrivaRootView`), Réglages compris. `nil` : bouton masqué.
    let onSelectEngine: ((AIEngineOption) -> Void)?
    /// Action « Tout effacer » (voir `LocalDataEraser`). `nil` : section masquée,
    /// comme `onSelectEngine` — aperçus et appel autonome n'ont ni historique
    /// ni favoris à effacer.
    let localDataEraser: LocalDataEraser?
    /// Cloud privé d'Apple ou appareil (mission A4) : instance PARTAGÉE, la Recherche lit la même.
    /// Son choix n'apparaît que si le cloud est proposé (contrainte de Ben du 2026-11-11).
    @Bindable private var appleModel: AppleIntelligenceModelCoordinator
    /// Pour le badge : hors connexion, le moteur Apple répond sur l'appareil (même calcul que l'envoi).
    private let connectivity: ConnectivityMonitor

    @State private var mlxSelectionStore: MLXModelSelectionStore
    @State private var cloudSelectionStore: CloudProviderSelectionStore
    @State private var customProviderStore: CustomProviderStore
    @State private var cloudConsentStore: CloudAIConsentStore
    @State private var instanceStore: CustomInstanceStore

    /// Feuille présentée et moteur confirmé dans la feuille (appliqué à sa fermeture seulement :
    /// l'appliquer pendant que la feuille est encore à l'écran reconstruirait la coquille sous
    /// elle, en pleine animation). INJECTÉS par le coordinateur de la fenêtre quand il y en a un
    /// (`TrivaRootCoordinator.settingsSheet`) : plier ou déplier l'iPhone Duo remplace cette vue, et
    /// la feuille ouverte doit rester ouverte (mission I1). Sans injection : état local.
    private let injectedSheet: Binding<SettingsSheet?>?
    private let injectedPendingEngine: Binding<AIEngineOption?>?
    @State private var localSheet: SettingsSheet?
    @State private var localPendingEngine: AIEngineOption?

    private var presentedSheet: Binding<SettingsSheet?> { injectedSheet ?? $localSheet }
    private var pendingEngine: Binding<AIEngineOption?> { injectedPendingEngine ?? $localPendingEngine }
    /// Pile injectée, `nil` : `localNavigationPath`. Voir le commentaire de tête.
    private let injectedNavigationPath: Binding<NavigationPath>?
    @State private var localNavigationPath = NavigationPath()

    init(
        selectedEngine: AIEngineOption? = nil,
        onSelectEngine: ((AIEngineOption) -> Void)? = nil,
        mlxSelectionStore: MLXModelSelectionStore = MLXModelSelectionStore(),
        cloudSelectionStore: CloudProviderSelectionStore = CloudProviderSelectionStore(),
        customProviderStore: CustomProviderStore = CustomProviderStore(),
        cloudConsentStore: CloudAIConsentStore = CloudAIConsentStore(),
        instanceStore: CustomInstanceStore = CustomInstanceStore(),
        localDataEraser: LocalDataEraser? = nil,
        navigationPath: Binding<NavigationPath>? = nil,
        presentedSheet: Binding<SettingsSheet?>? = nil,
        pendingEngine: Binding<AIEngineOption?>? = nil,
        appleModel: AppleIntelligenceModelCoordinator = .shared,
        connectivity: ConnectivityMonitor = .shared
    ) {
        _appleModel = Bindable(appleModel)
        self.connectivity = connectivity
        self.selectedEngine = selectedEngine
        self.onSelectEngine = onSelectEngine
        self.localDataEraser = localDataEraser
        _mlxSelectionStore = State(initialValue: mlxSelectionStore)
        _cloudSelectionStore = State(initialValue: cloudSelectionStore)
        _customProviderStore = State(initialValue: customProviderStore)
        _cloudConsentStore = State(initialValue: cloudConsentStore)
        _instanceStore = State(initialValue: instanceStore)
        injectedNavigationPath = navigationPath
        injectedSheet = presentedSheet
        injectedPendingEngine = pendingEngine
    }

    var body: some View {
        NavigationStack(path: injectedNavigationPath ?? $localNavigationPath) {
            Form {
                if let selectedEngine {
                    engineSection(for: selectedEngine)
                }
                apiKeySection
                searchSection
                storageSection
                // Recherche de l'appareil, widget, activité en direct, Raccourcis (chantier 2.1).
                SystemIntegrationsSection()
                // Lecture à voix haute (chantier 2.7) : cachée tant que la dictée n'est pas proposée.
                if VoiceSettingsPresentation.isVisible(voiceInputOffered: TrivaFeatureFlags.voiceInput) {
                    VoiceSettingsSection()
                }
                // Synchronisation iCloud (chantier 2.3, K3) : cachée tant qu'il n'y a pas de conteneur CloudKit.
                if CloudSyncSectionPresentation.isVisible(containerIdentifier: CloudSyncConfiguration.containerIdentifier) {
                    CloudSyncSection()
                }
                #if os(macOS)
                MacSettingsSection()
                #endif
                if let localDataEraser {
                    LocalDataEraseSection(eraser: localDataEraser)
                }
                // Dernière section (mission C3) : pages légales, licences, signalement.
                AboutSection()
            }
            .formStyle(.grouped)
            .navigationTitle(Text("Réglages", comment: "Les Réglages de Triva, pas l'app Réglages du système. Sert de destination (barre latérale, onglets) et de titre de l'écran."))
            .navigationDestination(for: SettingsRoute.self) { route in
                destination(for: route)
            }
        }
        // Une seule feuille, pilotée par un enum : deux modificateurs `.sheet`
        // sur la même vue sont une source connue de présentations ignorées.
        .sheet(item: presentedSheet, onDismiss: { applyPendingEngine() }) { sheet in
            sheetContent(for: sheet)
        }
        .task {
            appleModel.refreshStatus()
        }
    }

    // MARK: Sections

    private func engineSection(for engine: AIEngineOption) -> some View {
        let showsAppleModelChoice = engine == .appleIntelligence && appleModel.isPrivateCloudOffered
        return Section {
            // Composant partagé avec la Recherche (`DesignSystem/EngineBadge.swift`, mission C1).
            EngineBadge(badge: badge(for: engine))
                // Même rendu que sur la Recherche : écart symbole/texte fixe, et filet de ligne qui
                // part du bord (finding Q3 n°39).
                .labelStyle(.inline)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.engineBadge")
            if showsAppleModelChoice {
                AppleIntelligenceModelPicker(selection: $appleModel.effectivePreference)
            }
            if onSelectEngine != nil {
                Button(String(localized: "Changer de moteur", comment: "Change de moteur d'IA (Apple Intelligence, modèle local ou clé API) en cours de conversation. Trois usages : info-bulle et libellé VoiceOver du bouton, titre de l'écran de choix, titre de la feuille de choix. « Moteur » = moteur d'IA.")) {
                    presentedSheet.wrappedValue = .engineSelection
                }
                .accessibilityIdentifier("settings.changeEngine")
            }
        } header: {
            Text("Moteur IA", comment: "Titre de section des Réglages : le moteur d'IA actif (Apple Intelligence, modèle local ou clé API). « Moteur » = moteur d'IA.")
        } footer: {
            if showsAppleModelChoice {
                Text(AppleIntelligenceModelCopy.fallbackNote)
            }
        }
    }

    /// Badge du modèle que le prochain envoi utilisera, même calcul que la Recherche.
    private func badge(for engine: AIEngineOption) -> (icon: String, text: String, caption: String) {
        guard engine == .appleIntelligence else { return engine.privacyBadge }
        return engine.privacyBadge(appleRoute: appleModel.displayedRoute(isOffline: connectivity.isOffline))
    }

    /// Toujours visible, quel que soit le moteur actif : on peut préparer sa
    /// clé avant de basculer sur le moteur cloud. Le pied de section dit à
    /// quoi servent ces réglages quand le moteur actif est local.
    private var apiKeySection: some View {
        Section {
            Button(String(localized: "Gérer les clés API", comment: "Bouton des Réglages qui ouvre la feuille où l'utilisateur enregistre ses clés API personnelles (clés des fournisseurs d'IA en ligne).")) {
                presentedSheet.wrappedValue = .apiKeys
            }
            .accessibilityIdentifier("settings.apiKeys")
            NavigationLink(String(localized: "Fournisseur et modèle", comment: "Choix du fournisseur d'IA en ligne et du modèle à utiliser avec la clé API (moteur « Clé API personnelle »). Sert de ligne des Réglages qui ouvre l'écran et de titre de cet écran."), value: SettingsRoute.cloudModelPicker)
                .accessibilityIdentifier("settings.cloudModel")
        } header: {
            Text("Clé API personnelle", comment: "Nom d'un moteur d'IA en ligne : celui qui utilise la clé API personnelle de l'utilisateur chez un fournisseur. Sert de nom de carte dans le choix du moteur, de titre de section des Réglages et de titre du badge de confidentialité du moteur. « Clé » = clé API.")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ces réglages ne servent qu'avec le moteur «\u{00A0}Clé API personnelle\u{00A0}».", comment: "Pied de la section des clés API dans les Réglages. « Clé API personnelle » est le nom exact d'un moteur d'IA, à traduire comme dans le titre de cette section.")
                // Mention validée par Ben (`PaidKeyNotice`), la même qu'à l'accueil.
                Text(PaidKeyNotice.text)
                    .accessibilityIdentifier("legal.paidKeyNotice")
            }
        }
    }

    /// Tout ce qui décide où partent les recherches, quel que soit le moteur IA.
    ///
    /// Les clés de recherche en premier : c'est le réglage qui change quelque
    /// chose pour la plupart des gens, et l'invitation du chat y mène. « Avancé »
    /// ouvre une page à part (décision de Ben, 2026-11-12), comme Général >
    /// Informations dans les Réglages d'Apple : la liste d'instances ne concerne
    /// que ceux qui hébergent leur propre instance, elle n'a pas à alourdir
    /// cet écran.
    ///
    /// Pas d'état des clés sur la ligne : il faudrait lire le trousseau à
    /// chaque rendu (le piège décrit dans `BYOKProvidersView`). L'écran poussé
    /// le dit, source par source.
    private var searchSection: some View {
        Section(String(localized: "Recherche", comment: "Nom commun, pas un verbe. Trois usages : destination où l'on pose des questions à Triva (barre latérale, onglets, menu Aller), paramètre de l'action « Chercher dans l'historique » (le texte à chercher), titre de section des Réglages (où partent les recherches web : clés de recherche, instances).")) {
            NavigationLink(String(localized: "Clés de recherche", comment: "Clés API des services de recherche web (Brave, Tavily, Linkup). Sert de ligne des Réglages qui ouvre l'écran et de titre de cet écran. « Clé » = clé API."), value: SettingsRoute.searchKeys)
                .accessibilityIdentifier("settings.searchKeys")
            NavigationLink(String(localized: "Avancé", comment: "Réglages avancés de la recherche (instances SearXNG, filtre pour adultes). Sert de ligne des Réglages qui ouvre la page, et de titre de cette page. « Réglages » = les Réglages de Triva."), value: SettingsRoute.advanced)
                .accessibilityIdentifier("settings.advanced")
        }
    }

    private var storageSection: some View {
        Section(String(localized: "Stockage", comment: "Titre de section des Réglages : l'espace occupé sur l'appareil par les modèles d'IA locaux.")) {
            NavigationLink(String(localized: "Modèles MLX", comment: "Liste des modèles d'IA locaux (MLX) téléchargés et espace qu'ils occupent. Sert de ligne des Réglages qui ouvre l'écran et de titre de cet écran. MLX est un nom technique, il ne se traduit pas."), value: SettingsRoute.mlxStorage)
                .accessibilityIdentifier("settings.mlxStorage")
        }
    }

    // MARK: Navigation

    @ViewBuilder
    private func destination(for route: SettingsRoute) -> some View {
        switch route {
        case .cloudModelPicker:
            CloudModelPickerScreen(
                customPresets: customProviderStore.customPresets,
                selectionStore: cloudSelectionStore,
                onOpenAPIKeys: { presentedSheet.wrappedValue = .apiKeys }
            )
        case .mlxStorage:
            MLXStorageView(mlxSelectionStore: mlxSelectionStore, activeEngine: selectedEngine)
        case .advanced:
            AdvancedSettingsView(instanceStore: instanceStore)
        case .searxngInstances:
            SearXNGInstancesView(store: instanceStore)
        case .searchKeys:
            SearchKeysView()
        case .licenses:
            LicensesView()
        }
    }

    @ViewBuilder
    private func sheetContent(for sheet: SettingsSheet) -> some View {
        switch sheet {
        case .engineSelection:
            engineSelectionSheet
        case .apiKeys:
            apiKeysSheet
        }
    }

    private var engineSelectionSheet: some View {
        NavigationStack {
            AIEngineSelectionView(currentSelection: selectedEngine) { chosen in
                pendingEngine.wrappedValue = chosen
                presentedSheet.wrappedValue = nil
            }
            // Un vrai titre de barre : sans lui, « Annuler » flottait sur le contenu, qui passait
            // dessous quand on défilait (AX3, Duo plié ; findings Q3 n°19 et 20).
            .navigationTitle(Text("Changer de moteur", comment: "Change de moteur d'IA (Apple Intelligence, modèle local ou clé API) en cours de conversation. Trois usages : info-bulle et libellé VoiceOver du bouton, titre de l'écran de choix, titre de la feuille de choix. « Moteur » = moteur d'IA."))
            .macSheetTitleBar(String(localized: "Changer de moteur", comment: "Change de moteur d'IA (Apple Intelligence, modèle local ou clé API) en cours de conversation. Trois usages : info-bulle et libellé VoiceOver du bouton, titre de l'écran de choix, titre de la feuille de choix. « Moteur » = moteur d'IA."))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Explicite : celui du système sortirait en anglais.
                    Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif.")) {
                        presentedSheet.wrappedValue = nil
                    }
                    .keyboardShortcut(.cancelAction)
                }
            }
        }
        .settingsSheetFrame()
    }

    private var apiKeysSheet: some View {
        // Sélection cloud PARTAGÉE : supprimer ici la clé du fournisseur actif
        // doit effacer la sélection que lisent la Recherche et les autres
        // fenêtres (voir `BYOKProvidersView.selectionStore`).
        BYOKProvidersView(
            customStore: customProviderStore,
            selectionStore: cloudSelectionStore,
            consentStore: cloudConsentStore,
            onClose: { presentedSheet.wrappedValue = nil }
        )
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .settingsSheetFrame()
    }

    /// Appelée à la fermeture de toute feuille ; ne fait quelque chose que si
    /// un moteur a été confirmé, et s'il diffère du moteur actif — reconfirmer
    /// le même moteur ne doit pas reconstruire la coquille (conversation en
    /// cours perdue pour rien).
    private func applyPendingEngine() {
        guard let chosen = pendingEngine.wrappedValue else { return }
        pendingEngine.wrappedValue = nil
        guard chosen != selectedEngine else { return }
        onSelectEngine?(chosen)
    }
}

// MARK: - Destinations

/// Destinations poussées dans la pile des Réglages. `nonisolated` : sous
/// `-default-isolation=MainActor`, un `Hashable` hérité du main actor serait
/// une conformance isolée, qu'une API générique de navigation peut refuser.
/// Interne, et non plus privé : `TrivaRootCoordinator` en détient la pile.
nonisolated enum SettingsRoute: Hashable {
    case cloudModelPicker
    case mlxStorage
    case advanced
    case searxngInstances
    case searchKeys
    case licenses
}

// MARK: - Types internes à l'écran

/// Feuilles présentées par les Réglages (une à la fois). Interne : le coordinateur de la fenêtre en détient
/// la valeur courante (mission I1).
nonisolated enum SettingsSheet: String, Identifiable {
    case engineSelection
    case apiKeys

    var id: String { rawValue }
}

/// Choix cloud privé d'Apple / appareil (mission A4), en sélecteur système intégré à la liste :
/// une ligne par option, son titre et sa phrase. Chaque changement est appliqué tout de suite,
/// comme tout réglage système ; la Recherche le lit au prochain envoi et son badge suit aussitôt
/// (instance partagée).
private struct AppleIntelligenceModelPicker: View {
    @Binding var selection: AppleIntelligenceModelKind

    var body: some View {
        Picker(String(localized: "Modèle d'Apple Intelligence", comment: "Libellé VoiceOver (non affiché à l'écran) du sélecteur qui choisit où tourne le modèle d'Apple Intelligence : cloud privé d'Apple ou modèle sur l'appareil. « Apple Intelligence » ne se traduit pas."), selection: $selection) {
            ForEach(AppleIntelligenceModelKind.allCases, id: \.self) { kind in
                VStack(alignment: .leading, spacing: 4) {
                    Text(AppleIntelligenceModelCopy.title(for: kind))
                    Text(AppleIntelligenceModelCopy.detail(for: kind))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .tag(kind)
            }
        }
        .pickerStyle(.inline)
        #if os(iOS)
        .labelsHidden()
        #endif
        .accessibilityIdentifier("settings.appleModelPicker")
    }
}

/// Construit le view model du sélecteur fournisseur/modèle UNE fois par
/// affichage, à l'apparition : construit dans la destination elle-même, il
/// serait refait à chaque évaluation de la pile, avec ses lectures Keychain
/// synchrones sur le main actor (le piège décrit dans `BYOKProvidersView`).
/// Une nouvelle poussée repart d'un view model neuf : une clé ajoutée entre
/// deux visites apparaît (sa liste de fournisseurs est figée à
/// l'initialisation). Les fournisseurs personnalisés sont passés
/// explicitement : la valeur par défaut `[]` du view model les cacherait.
private struct CloudModelPickerScreen: View {
    let customPresets: [CloudProviderPreset]
    let selectionStore: CloudProviderSelectionStore
    /// Ouvre la feuille « Clés API » : seule suite possible quand aucune clé n'est enregistrée.
    let onOpenAPIKeys: () -> Void

    @State private var viewModel: CloudProviderModelPickerViewModel?

    var body: some View {
        Group {
            if let viewModel {
                CloudProviderModelPickerView(viewModel: viewModel, onOpenAPIKeys: onOpenAPIKeys)
            } else {
                Color.clear
            }
        }
        // Vrai titre de barre, comme les autres écrans des Réglages : le titre posé dans le contenu
        // laissait la barre vide et ne s'alignait pas sur le bouton retour (finding Q3 n°21).
        .navigationTitle(Text("Fournisseur et modèle", comment: "Choix du fournisseur d'IA en ligne et du modèle à utiliser avec la clé API (moteur « Clé API personnelle »). Sert de ligne des Réglages qui ouvre l'écran et de titre de cet écran."))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            makeViewModelIfNeeded()
        }
    }

    private func makeViewModelIfNeeded() {
        guard viewModel == nil else { return }
        viewModel = CloudProviderModelPickerViewModel(customPresets: customPresets, selectionStore: selectionStore)
    }
}

private extension View {
    /// Sur Mac, une feuille prend la taille idéale de son contenu, ce qui
    /// donne une fenêtre minuscule autour d'une `ScrollView`. Taille plancher
    /// sur Mac uniquement ; sans effet sur iPhone et iPad.
    @ViewBuilder
    func settingsSheetFrame() -> some View {
        #if os(macOS)
        frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 640)
        #else
        self
        #endif
    }
}

// MARK: - Previews

#Preview("Apple Intelligence") {
    SettingsView(selectedEngine: .appleIntelligence, onSelectEngine: { _ in })
}

#Preview("Clé API personnelle") {
    SettingsView(selectedEngine: .cloudBYOK, onSelectEngine: { _ in })
        .preferredColorScheme(.dark)
}

#Preview("Avant intégration (moteur non fourni)") {
    SettingsView()
}

#Preview("Apple Intelligence, cloud privé proposé") {
    SettingsView(
        selectedEngine: .appleIntelligence,
        onSelectEngine: { _ in },
        appleModel: AppleIntelligenceModelCoordinator(
            probe: FixedPrivateCloudProbe(status: .available),
            preferenceStore: AppleIntelligenceModelPreference(userDefaults: UserDefaults(suiteName: "preview.appleModel") ?? .standard)
        )
    )
}
