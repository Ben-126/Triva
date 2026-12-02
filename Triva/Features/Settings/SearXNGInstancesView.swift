//
//  SearXNGInstancesView.swift
//  Triva
//
//  Created by ben podrojsky on 04/10/2026.
//

import SwiftUI

/// Écran « Instances SearXNG » (1.15, Réglages > Recherche > Avancé) : voir
/// et éditer la liste d'instances que la recherche essaie, dans l'ordre.
///
/// Toute la logique vit dans `CustomInstanceStore` (validation, surcouche
/// persistée, sondes) ; cette vue ne fait qu'afficher et relayer. Composants
/// système (`Form`, swipe, menu contextuel) et non du verre : les réglages
/// sont l'écran où l'app doit ressembler au reste du système (DESIGN.md :
/// le verre est réservé aux barres, badges et cartes interactives).
///
/// Poussée dans la pile des Réglages : pas de `NavigationStack` ici (une pile
/// imbriquée dans une autre donne une double barre et des liens cassés).
///
/// Chaque action a deux chemins — balayage sur iPhone/iPad, menu contextuel
/// partout (le Mac n'a pas de balayage) — plus le bouton « Tester » visible.
/// Tous les libellés sont écrits en clair : sans localisation française dans
/// le projet, ceux fournis par le système (`onDelete`, bouton « Annuler »
/// implicite d'une boîte de dialogue) sortiraient en anglais.
struct SearXNGInstancesView: View {
    let store: CustomInstanceStore

    @State private var newAddress = ""
    @State private var inputError: CustomInstanceError?
    /// Adresse locale validée, en attente de confirmation explicite.
    @State private var pendingLocalCandidate: SearXNGInstanceCandidate?
    @State private var isConfirmingReset = false
    @State private var actionError: CustomInstanceError?

    var body: some View {
        Form {
            if store.defaultListLoadFailed {
                Section {
                    Label(String(localized: "La liste par défaut n'a pas pu être chargée.", comment: "Avertissement en tête de l'écran des instances SearXNG : la liste d'instances de recherche fournie avec l'app n'a pas pu être lue."), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
            addSection
            if !store.customInstances.isEmpty {
                Section(String(localized: "Tes instances", comment: "Titre de la section qui liste les instances SearXNG (serveurs de recherche) ajoutées par l'utilisateur.")) {
                    instanceRows(store.customInstances)
                }
            }
            if !store.defaultSectionInstances.isEmpty || store.hiddenDefaultCount > 0 {
                defaultsSection
            }
            automaticSection
            actionsSection
        }
        .formStyle(.grouped)
        .navigationTitle(Text("Instances SearXNG", comment: "Titre de l'écran qui gère les instances SearXNG (serveurs de recherche web publics ou personnels) utilisées par Triva. SearXNG est un nom propre."))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(actionError?.userFacingMessage ?? "", isPresented: isShowingActionError) {
            Button(String(localized: "OK", comment: "Bouton qui ferme un message ou une alerte d'erreur : écran des instances SearXNG, suppression d'un modèle d'IA local, autres alertes d'erreur."), role: .cancel) {}
        }
    }

    // MARK: Sections

    /// La confirmation d'adresse locale est attachée au bouton « Ajouter » (et
    /// non à la liste) : sur iPad et Mac, elle s'ouvre depuis lui, comme dans
    /// `FavoritesView`. Un seul `confirmationDialog` par vue, de surcroît.
    private var addSection: some View {
        Section {
            TextField(text: $newAddress, prompt: Text(verbatim: "https://searx.exemple.org")) {
                Text("Adresse", comment: "Libellé VoiceOver du champ où l'utilisateur saisit l'adresse web (URL) d'une instance SearXNG.")
            }
                .autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
                .onSubmit(submit)
            // Style de bouton même désactivé : sinon, même gris que l'adresse d'exemple (finding 37).
            Button(String(localized: "Ajouter", comment: "Bouton de validation d'un formulaire d'ajout dans les Réglages de Triva. Deux usages : ajoute l'instance SearXNG dont l'adresse vient d'être saisie, ou enregistre le nouveau fournisseur d'IA personnalisé. Verbe à l'infinitif."), action: submit)
                .buttonStyle(.glass)
                .disabled(isAddressEmpty)
                .confirmationDialog(
                    Text("Adresse locale", comment: "Titre de la confirmation affichée quand l'adresse saisie est celle d'un serveur du réseau local (adresse privée)."),
                    isPresented: isConfirmingLocalAddress,
                    titleVisibility: .visible,
                    presenting: pendingLocalCandidate
                ) { candidate in
                    Button(String(localized: "Ajouter quand même", comment: "Bouton de la confirmation d'adresse locale : ajoute l'instance malgré tout.")) { commit(candidate) }
                    // Explicite : celui du système sortirait en anglais.
                    Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), role: .cancel) {}
                } message: { _ in
                    Text("Cette instance ne répondra que depuis ton réseau local ou ton VPN.", comment: "Message de la confirmation d'ajout d'une instance SearXNG dont l'adresse est locale : elle ne sera joignable que depuis le réseau local ou un VPN.")
                }
        } header: {
            Text("Ajouter une instance", comment: "Titre de la section où l'utilisateur saisit l'adresse d'une nouvelle instance SearXNG (serveur de recherche).")
        } footer: {
            addFooter
        }
        .onChange(of: newAddress) { _, _ in
            inputError = nil
        }
    }

    @ViewBuilder
    private var addFooter: some View {
        if let inputError {
            Label(inputError.userFacingMessage, systemImage: "exclamationmark.triangle")
        } else {
            Text("L'instance doit accepter le format JSON. Tes instances sont essayées avant celles par défaut.", comment: "Pied de la section d'ajout d'une instance SearXNG : l'instance doit répondre en JSON ; les instances de l'utilisateur passent avant celles fournies avec l'app.")
        }
    }

    private var defaultsSection: some View {
        Section {
            instanceRows(store.defaultSectionInstances)
        } header: {
            Text("Par défaut", comment: "Instances SearXNG fournies avec l'app (par opposition à celles de l'utilisateur). Sert de titre de section et de valeur de la ligne « Instances SearXNG » quand la liste n'a pas été modifiée.")
        } footer: {
            if store.hiddenDefaultCount > 0 {
                Text(verbatim: hiddenCountText)
            }
        }
    }

    /// Toujours présente, même vide : c'est le seul endroit qui dit que Triva
    /// complète la liste tout seul, et pourquoi elle ne le fait pas en ce moment.
    private var automaticSection: some View {
        Section {
            let instances = store.automaticInstances
            if instances.isEmpty {
                Text(verbatim: automaticEmptyText)
                    .foregroundStyle(.secondary)
            } else {
                instanceRows(instances, rowIdentifier: "searxng.row.automatic")
            }
        } header: {
            Text("Ajoutées automatiquement", comment: "Titre de la section des instances SearXNG que Triva ajoute tout seul à partir de l'annuaire public searx.space.")
        } footer: {
            Text(verbatim: automaticFooterText)
        }
    }

    private var actionsSection: some View {
        Section {
            Button(String(localized: "Tester toutes les instances", comment: "Bouton qui teste la connexion de chaque instance SearXNG de la liste.")) {
                Task { await store.testAllConnectivity() }
            }
            .disabled(isTestingEveryInstance)
            if store.isCustomized {
                Button(String(localized: "Revenir à la liste par défaut", comment: "Bouton qui efface les instances SearXNG de l'utilisateur et rétablit la liste fournie avec l'app (une confirmation suit)."), role: .destructive) {
                    isConfirmingReset = true
                }
                .accessibilityIdentifier("searxng.reset")
                .confirmationDialog(
                    Text("Revenir à la liste par défaut\u{00A0}?", comment: "Titre de la confirmation avant de rétablir la liste d'instances SearXNG fournie avec l'app."),
                    isPresented: $isConfirmingReset,
                    titleVisibility: .visible
                ) {
                    Button(String(localized: "Rétablir la liste", comment: "Bouton destructif de la confirmation : rétablit la liste d'instances SearXNG par défaut."), role: .destructive) { store.resetToDefaults() }
                    Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), role: .cancel) {}
                } message: {
                    Text("Tes instances seront retirées et les instances masquées reviendront.", comment: "Message de la confirmation de rétablissement de la liste d'instances SearXNG par défaut : les instances de l'utilisateur disparaissent, celles qu'il avait masquées reviennent.")
                }
            }
        } footer: {
            Text("Si une instance ne répond pas, Triva passe à la suivante.", comment: "Pied de l'écran des instances SearXNG : si un serveur de recherche ne répond pas, Triva essaie le suivant de la liste.")
        }
    }

    private func instanceRows(_ instances: [URL], rowIdentifier: String = "searxng.row") -> some View {
        ForEach(instances, id: \.self) { instance in
            SearXNGInstanceRow(
                address: SearXNGInstanceAddress.displayAddress(for: instance),
                isLocalOrPrivate: SearXNGInstanceAddress.isLocalOrPrivate(url: instance),
                connectivity: store.connectivity(for: instance),
                onTest: { test(instance) }
            )
            .accessibilityIdentifier(rowIdentifier)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                removeButton(for: instance)
            }
            .contextMenu {
                Button(String(localized: "Tester", comment: "Teste si un serveur de recherche SearXNG répond. Deux usages : bouton d'une ligne d'instance et action du menu contextuel d'une instance."), systemImage: "network") { test(instance) }
                removeButton(for: instance)
            }
        }
    }

    /// Absent quand il ne reste qu'une instance : proposer une action vouée à
    /// échouer (`cannotRemoveLastInstance`) serait pire que de ne rien
    /// proposer. « Retirer » plutôt que « Supprimer » : pour une instance par
    /// défaut, c'est un masquage réversible (« Revenir à la liste par défaut »).
    @ViewBuilder
    private func removeButton(for instance: URL) -> some View {
        if store.canRemove(instance) {
            Button(role: .destructive) {
                remove(instance)
            } label: {
                Label(String(localized: "Retirer", comment: "LÉGAL — Action courte qui retire un élément d'une liste ou retire un accord. Trois usages : retire une réponse des favoris (balayage et bouton rouge de la confirmation), retire une instance SearXNG (balayage, menu contextuel ; pour une instance par défaut, c'est un masquage réversible), bouton de confirmation qui retire l'accord d'envoi des questions à un fournisseur d'IA. Verbe à l'infinitif."), systemImage: "minus.circle")
            }
        }
    }

    // MARK: États dérivés

    private var isAddressEmpty: Bool {
        newAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isTestingEveryInstance: Bool {
        store.testableInstances.allSatisfy { store.connectivity(for: $0) == .testing }
    }

    private var hiddenCountText: String {
        store.hiddenDefaultCount == 1
            ? String(localized: "1 instance par défaut masquée.", comment: "Pied de la section des instances par défaut : une seule instance de la liste fournie avec l'app a été masquée par l'utilisateur.")
            : String(localized: "\(store.hiddenDefaultCount) instances par défaut masquées.", comment: "Pied de la section des instances par défaut : %lld (au moins 2) instances de la liste fournie avec l'app ont été masquées par l'utilisateur.")
    }

    private var automaticEmptyText: String {
        store.overrides.hidesEveryDefault(of: store.defaultInstances)
            ? String(localized: "Aucune : tu as retiré toutes les instances par défaut, Triva n'en ajoute donc pas.", comment: "Section des instances ajoutées automatiquement, vide : l'utilisateur a retiré toutes les instances par défaut, donc Triva n'en ajoute pas.")
            : String(localized: "Aucune pour le moment.", comment: "Section des instances ajoutées automatiquement, vide pour le moment.")
    }

    private var automaticFooterText: String {
        let source = String(localized: "Instances publiques vérifiées, tirées de l'annuaire searx.space. Elles sont essayées après les autres.", comment: "Pied de la section des instances SearXNG ajoutées automatiquement : serveurs publics vérifiés de l'annuaire searx.space, essayés après les instances de l'utilisateur et celles par défaut.")
        // Phrases entières mises bout à bout, séparées par une espace : chaque morceau est une clé complète.
        let hidden: String
        switch store.hiddenAutomaticCount {
        case 0: return source
        case 1: hidden = String(localized: "1 instance masquée.", comment: "Suite du pied de la section des instances automatiques : une instance ajoutée automatiquement a été masquée par l'utilisateur.")
        case let count: hidden = String(localized: "\(count) instances masquées.", comment: "Suite du pied de la section des instances automatiques : %lld (au moins 2) instances ajoutées automatiquement ont été masquées par l'utilisateur.")
        }
        return [source, hidden].joined(separator: " ")
    }

    private var isConfirmingLocalAddress: Binding<Bool> {
        Binding(
            get: { pendingLocalCandidate != nil },
            set: { isPresented in
                if !isPresented { pendingLocalCandidate = nil }
            }
        )
    }

    private var isShowingActionError: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { isPresented in
                if !isPresented { actionError = nil }
            }
        )
    }

    // MARK: Actions

    /// Validation d'abord, ajout ensuite : une adresse locale ou privée passe
    /// par une confirmation (elle ne répondra pas hors du réseau local),
    /// les autres sont ajoutées tout de suite.
    private func submit() {
        guard !isAddressEmpty else { return }
        do {
            let candidate = try store.candidate(from: newAddress)
            if candidate.isLocalOrPrivate {
                pendingLocalCandidate = candidate
            } else {
                commit(candidate)
            }
        } catch {
            report(inputError: error)
        }
    }

    /// Ajoute puis teste aussitôt : savoir tout de suite si l'instance répond
    /// en JSON est la seule information qui compte après un ajout.
    private func commit(_ candidate: SearXNGInstanceCandidate) {
        do {
            let added = try store.add(candidate)
            newAddress = ""
            test(added)
        } catch {
            report(inputError: error)
        }
    }

    /// Message affiché sous le champ ET annoncé à VoiceOver : sans annonce, un
    /// utilisateur VoiceOver ne saurait pas que l'ajout a échoué (même principe
    /// que `ProviderAPIKeyEntryView.announce(error:)`).
    private func report(inputError error: any Error) {
        let instanceError = (error as? CustomInstanceError) ?? .invalidAddress
        inputError = instanceError
        AccessibilityNotification.Announcement(String(localized: "Erreur : \(instanceError.userFacingMessage)", comment: "Annonce VoiceOver ou bandeau d'erreur ; %@ = explication de l'erreur, déjà traduite. Quatre usages : échec de validation d'une clé API, erreur de validation, erreur à l'ajout d'une instance SearXNG, bandeau d'erreur sous la conversation.")).post()
    }

    private func remove(_ instance: URL) {
        do {
            try store.remove(instance)
        } catch {
            actionError = (error as? CustomInstanceError) ?? .notInList
        }
    }

    /// Tâche non structurée volontairement : le store survit à l'écran, un
    /// test lancé puis quitté se termine et son résultat est là au retour.
    private func test(_ instance: URL) {
        Task { await store.testConnectivity(of: instance) }
    }
}

// MARK: - Ligne

/// Une instance : adresse, mention « réseau local » éventuelle, résultat du
/// dernier test, bouton « Tester » (ou indicateur pendant le test).
///
/// Disposition verticale aux tailles de texte d'accessibilité : sur une
/// ligne, l'adresse et le bouton se disputeraient une largeur trop étroite.
private struct SearXNGInstanceRow: View {
    let address: String
    let isLocalOrPrivate: Bool
    let connectivity: SearXNGInstanceConnectivity?
    let onTest: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            details
                .frame(maxWidth: .infinity, alignment: .leading)
            trailingControl
        }
        .padding(.vertical, 4)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Une ligne, coupée au milieu : à AX3, le retour à la ligne inventait des tirets
            // (« searx.tiekoetter.-com »), et l'adresse affichée n'était plus valide (finding 40).
            Text(verbatim: address)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
            if isLocalOrPrivate {
                Text("Réseau local uniquement", comment: "Mention sous l'adresse d'une instance SearXNG située sur le réseau local : elle ne répond que depuis ce réseau.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let connectivity, let summary = connectivity.summary {
                statusLabel(summary, isReachable: Self.isReachable(connectivity))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Seul le succès prend la couleur d'accent : un coup d'œil suffit pour
    /// repérer les instances qui marchent, sans code couleur supplémentaire.
    private func statusLabel(_ summary: String, isReachable: Bool) -> some View {
        Label {
            Text(verbatim: summary)
        } icon: {
            if isReachable {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.tint)
            } else {
                Image(systemName: "exclamationmark.triangle")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var trailingControl: some View {
        if connectivity == .testing {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel(Text("Test de \(address) en cours", comment: "Libellé VoiceOver de l'indicateur de progression du test d'une instance SearXNG ; %@ = adresse de l'instance."))
        } else {
            Button(String(localized: "Tester", comment: "Teste si un serveur de recherche SearXNG répond. Deux usages : bouton d'une ligne d'instance et action du menu contextuel d'une instance."), action: onTest)
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("Tester \(address)", comment: "Libellé VoiceOver du bouton de test d'une instance SearXNG ; %@ = adresse de l'instance."))
        }
    }

    private static func isReachable(_ connectivity: SearXNGInstanceConnectivity) -> Bool {
        if case .reachable = connectivity {
            return true
        }
        return false
    }
}

// MARK: - Previews

/// Client SearXNG factice : jamais de vrai réseau dans une préview. Un
/// `actor`, comme `PreviewSearXNGClient` dans `ChatView.swift` (requis par
/// `SearXNGSearching: Sendable`). Répond tout de suite, sauf pour les
/// adresses contenant « opnxng », qui échouent, pour montrer les deux états.
private actor InstancesPreviewClient: SearXNGSearching {
    func search(query: String, options: SearXNGSearchOptions, instance: URL) async throws -> SearXNGSearchResponse {
        if instance.absoluteString.contains("opnxng") {
            throw URLError(.timedOut)
        }
        let result = SearXNGSearchResult(
            title: "Exemple", url: "https://exemple.org",
            content: nil, imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil
        )
        return SearXNGSearchResponse(results: [result], suggestions: [])
    }
}

private func previewInstanceStore(
    suiteName: String,
    defaults: [URL],
    loadFailed: Bool = false,
    directory: [String] = []
) -> CustomInstanceStore {
    let directoryStore = SearXNGDirectoryStore()
    directoryStore.save(SearXNGDirectorySnapshot(instances: directory))
    return CustomInstanceStore(
        defaultInstances: defaults,
        defaultListLoadFailed: loadFailed,
        userDefaults: UserDefaults(suiteName: suiteName) ?? .standard,
        client: InstancesPreviewClient(),
        directory: directoryStore
    )
}

private func previewDefaultInstances() -> [URL] {
    ["https://baresearch.org", "https://opnxng.com", "https://priv.au", "https://searx.tiekoetter.com"]
        .compactMap { URL(string: $0) }
}

#Preview("Liste par défaut, testée") {
    let store = previewInstanceStore(suiteName: "preview.searxngInstances.defaults", defaults: previewDefaultInstances())
    return NavigationStack {
        SearXNGInstancesView(store: store)
    }
    .task { await store.testAllConnectivity() }
}

#Preview("Avec des instances de l'annuaire") {
    NavigationStack {
        SearXNGInstancesView(
            store: previewInstanceStore(
                suiteName: "preview.searxngInstances.directory",
                defaults: previewDefaultInstances(),
                directory: ["https://annuaire-un.example", "https://annuaire-deux.example"]
            )
        )
    }
}

#Preview("Personnalisée") {
    let store = previewInstanceStore(suiteName: "preview.searxngInstances.custom", defaults: previewDefaultInstances())
    if let candidate = try? store.candidate(from: "searx.maison.local") {
        _ = try? store.add(candidate)
    }
    return NavigationStack {
        SearXNGInstancesView(store: store)
    }
}

#Preview("Liste par défaut illisible") {
    NavigationStack {
        SearXNGInstancesView(
            store: previewInstanceStore(suiteName: "preview.searxngInstances.failed", defaults: [], loadFailed: true)
        )
    }
}
