//
//  SearchKeysView.swift
//  Triva
//
//  Created by ben podrojsky on 04/11/2026.
//

import SwiftUI

/// Écran « Clés de recherche » (mission RI2, Réglages > Recherche) : les clés personnelles Brave,
/// Tavily et Linkup, facultatives, qui passent avant les instances SearXNG publiques (`WebSearchChain`). On
/// y arrive aussi depuis le chat, quand toutes les sources ont échoué (`SearchKeyInvitationView`).
///
/// Toute la logique vit dans `SearchKeysViewModel` ; cette vue ne fait qu'afficher et relayer.
/// Composants système (`Form`) et non du verre, comme `SearXNGInstancesView` : les réglages sont
/// l'écran où l'app doit ressembler au reste du système (DESIGN.md). Tous les libellés sont écrits
/// en clair : sans localisation française dans le projet, ceux du système sortiraient en anglais.
///
/// Poussée dans la pile des Réglages : pas de `NavigationStack` ici (une pile imbriquée dans une
/// autre donne une double barre et des liens cassés).
struct SearchKeysView: View {
    @State private var viewModel: SearchKeysViewModel

    /// La valeur par défaut est réévaluée à chaque rendu du parent, sans coût : l'init de
    /// `SearchKeysViewModel` ne lit pas le trousseau, et seule la première instance est gardée.
    init(viewModel: SearchKeysViewModel = SearchKeysViewModel()) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Form {
            Section {
                Text("Une clé Brave, Tavily ou Linkup fait passer tes recherches d'abord par ce service : des résultats plus fiables que les instances publiques, quel que soit ton moteur IA.", comment: "Explication en tête de l'écran des clés de recherche. Brave, Tavily et Linkup sont des services de recherche web (noms propres). « Clé » = clé API ; « instances publiques » = serveurs de recherche SearXNG ouverts à tous ; « moteur IA » = moteur d'IA.")
            } footer: {
                Text("Facultatif. Ta clé reste dans le Trousseau de cet appareil et ne part que vers ce service. Chaque test consomme une requête de ton quota.", comment: "Pied de l'écran des clés de recherche. « Trousseau » = le Trousseau d'accès d'Apple (Keychain), à traduire par le nom officiel d'Apple dans la langue. « Clé » = clé API.")
            }
            Section {
                Text(CloudWebSearchCostNotice.sentence)
            } header: {
                Text("Recherche par ton fournisseur IA", comment: "Titre d'une section de l'écran des clés de recherche : la recherche web fournie par le fournisseur d'IA de l'utilisateur (par exemple OpenAI), avec sa clé API.")
            }
            // Ordre d'essai de la chaîne : l'écran montre d'abord la clé qui sert d'abord.
            ForEach(BYOKSearchSource.preferenceOrder, id: \.self) { source in
                SearchKeySection(source: source, viewModel: viewModel)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text("Clés de recherche", comment: "Clés API des services de recherche web (Brave, Tavily, Linkup). Sert de ligne des Réglages qui ouvre l'écran et de titre de cet écran. « Clé » = clé API."))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            viewModel.reload()
        }
    }
}

// MARK: - Section d'une source

/// Une source : le champ et le lien d'obtention tant qu'aucune clé n'est enregistrée, puis l'état
/// et les actions sur la clé. Le résultat de la dernière action est dans le pied de section.
///
/// La saisie reste ici, dans le `@State` du champ, jamais dans le modèle : c'est la seule copie en
/// clair de la clé hors du trousseau, vidée dès qu'elle est enregistrée. Une clé enregistrée n'est
/// jamais réaffichée, pas même masquée : pour la changer, on la supprime et on en saisit une autre.
private struct SearchKeySection: View {
    let source: BYOKSearchSource
    let viewModel: SearchKeysViewModel

    @State private var draft = ""
    @State private var isConfirmingDeletion = false

    var body: some View {
        let entry = viewModel.entry(for: source)
        Section {
            if entry.hasStoredKey {
                storedKeyRows(entry)
            } else {
                draftRows(entry)
            }
        } header: {
            Text(verbatim: source.displayName)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let feedback = entry.feedback {
                    SearchKeyFeedbackLabel(feedback: feedback)
                }
                // Texte secondaire du pied de section, sans alerte (DESIGN.md).
                if let note = source.legalNote {
                    Text(note)
                        .accessibilityIdentifier("searchKeys.legalNote.\(source.rawValue)")
                }
            }
        }
    }

    // MARK: Lignes

    @ViewBuilder
    private func draftRows(_ entry: SearchKeyEntry) -> some View {
        SecureField(text: $draft, prompt: Text("Colle ta clé", comment: "Texte indicatif du champ où l'utilisateur colle sa clé API d'un service de recherche web.")) {
            Text("Clé \(source.displayName)", comment: "Libellé VoiceOver du champ de saisie de la clé API d'un service de recherche ; %@ = nom du service (Brave, Tavily ou Linkup).")
        }
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .disabled(entry.isTesting)
            .onSubmit(submitDraft)
            .accessibilityIdentifier("searchKeys.field.\(source.rawValue)")

        Button(action: submitDraft) {
            SearchKeyTestLabel(title: String(localized: "Tester et enregistrer", comment: "Bouton qui teste la clé API saisie auprès du service de recherche (une requête de son quota), puis l'enregistre si elle est valide."), isTesting: entry.isTesting)
        }
        // Style de bouton même désactivé : en texte nu, il avait le gris du placeholder « Colle ta
        // clé » juste au-dessus, on ne voyait pas qu'il y avait un bouton (QA Q3, finding 37).
        .buttonStyle(.glass)
        .disabled(!entry.canSubmit(draft: draft))
        .accessibilityIdentifier("searchKeys.save.\(source.rawValue)")

        if let keyPageURL = source.keyPageURL {
            Link(destination: keyPageURL) {
                // Retrait suspendu à AX3 (finding 36).
                HangingLabel(String(localized: "Obtenir une clé \(source.displayName)", comment: "Lien qui ouvre le site du service de recherche pour y créer une clé API ; %@ = nom du service (Brave, Tavily ou Linkup)."), systemImage: "arrow.up.forward.square")
            }
            .accessibilityIdentifier("searchKeys.link.\(source.rawValue)")
        }
    }

    /// La confirmation de suppression est attachée à son bouton : sur iPad et Mac, elle s'ouvre
    /// depuis lui. Elle existe parce que la clé n'est plus lisible nulle part dans l'app, et que
    /// plusieurs services ne la montrent qu'à sa création.
    @ViewBuilder
    private func storedKeyRows(_ entry: SearchKeyEntry) -> some View {
        Label(String(localized: "Clé enregistrée", comment: "Indique qu'une clé API est déjà enregistrée dans le Trousseau, pour un service de recherche ou pour un fournisseur d'IA. La clé n'est jamais réaffichée."), systemImage: "key")
            // La copie en clair de la saisie ne survit pas à l'enregistrement, quel qu'en soit le
            // chemin : ce champ, ou une autre fenêtre vue à la relecture du trousseau.
            .onAppear { draft = "" }

        Button {
            Task {
                await viewModel.testStoredKey(for: source)
                announceResult()
            }
        } label: {
            SearchKeyTestLabel(title: String(localized: "Tester la clé", comment: "Bouton qui retest la clé API enregistrée auprès du service de recherche (consomme une requête de son quota)."), isTesting: entry.isTesting)
        }
        .disabled(entry.isTesting)

        Button(String(localized: "Supprimer la clé", comment: "Supprime la clé API enregistrée pour un service de recherche. Deux usages : bouton qui demande la suppression et bouton destructif de la confirmation."), role: .destructive) {
            isConfirmingDeletion = true
        }
        .disabled(entry.isTesting)
        .confirmationDialog(
            Text("Supprimer la clé \(source.displayName)\u{00A0}?", comment: "Titre de la confirmation de suppression d'une clé API de service de recherche ; %@ = nom du service (Brave, Tavily ou Linkup)."),
            isPresented: $isConfirmingDeletion,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Supprimer la clé", comment: "Supprime la clé API enregistrée pour un service de recherche. Deux usages : bouton qui demande la suppression et bouton destructif de la confirmation."), role: .destructive) {
                viewModel.deleteKey(for: source)
                announceResult()
            }
            // Explicite : celui du système sortirait en anglais.
            Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), role: .cancel) {}
        } message: {
            Text("Triva ne l'utilisera plus. Pour la retrouver, il faudra la saisir à nouveau.", comment: "Message de la confirmation de suppression d'une clé API de service de recherche. « La » = la clé.")
        }
    }

    // MARK: Actions

    /// Tâche non structurée volontairement : quitter l'écran pendant le test ne l'annule pas, la clé
    /// est enregistrée si elle est valide. C'est ce que l'utilisateur vient de demander.
    private func submitDraft() {
        guard viewModel.entry(for: source).canSubmit(draft: draft) else { return }
        let rawKey = draft
        Task {
            await viewModel.testAndSave(rawKey: rawKey, for: source)
            announceResult()
        }
    }

    /// Sans annonce, un utilisateur VoiceOver ne saurait pas que le test vient de se terminer : le
    /// pied de section ne prend pas le focus (même principe que `SearXNGInstancesView`).
    ///
    /// À la fin de l'action et non dans un `.onChange` sur la `Section` : un modificateur posé sur
    /// une section de `Form` peut se répartir sur ses lignes, et ces lignes changent au moment même
    /// où l'état bascule. L'annonce pourrait se répéter, ou se perdre.
    private func announceResult() {
        guard let feedback = viewModel.entry(for: source).feedback else { return }
        // Échec : une seule chaîne localisée (l'ordre des mots peut changer d'une langue à l'autre).
        let announcement = feedback.isPositive
            ? "\(source.displayName), \(feedback.message)"
            : String(localized: "\(source.displayName), Erreur : \(feedback.message)", comment: "Annonce VoiceOver du résultat d'un test de clé API qui a échoué ; le premier %@ = nom du service de recherche (Brave, Tavily ou Linkup), le second = message d'erreur déjà traduit.")
        AccessibilityNotification.Announcement(announcement).post()
    }
}

// MARK: - Composants

/// Titre d'un bouton de test, remplacé par un indicateur pendant le test.
private struct SearchKeyTestLabel: View {
    let title: String
    let isTesting: Bool

    var body: some View {
        if isTesting {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Test en cours…", comment: "Texte du bouton de test de clé API pendant que le test est en cours.")
            }
            .accessibilityElement(children: .combine)
        } else {
            Text(verbatim: title)
        }
    }
}

/// Résultat de la dernière action. Seul le succès prend la couleur d'accent : même convention que
/// le test d'une instance dans `SearXNGInstancesView`.
private struct SearchKeyFeedbackLabel: View {
    let feedback: SearchKeyFeedback

    var body: some View {
        Label {
            Text(verbatim: feedback.message)
        } icon: {
            if feedback.isPositive {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.tint)
            } else {
                Image(systemName: "exclamationmark.triangle")
            }
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Aperçus

/// Trousseau factice : jamais le vrai trousseau de l'appareil dans un aperçu.
private final class PreviewSearchKeychain: APIKeyStoring, @unchecked Sendable {
    private var items: [String: String]

    init(items: [String: String] = [:]) {
        self.items = items
    }

    func apiKey(account: String) throws -> String? { items[account] }
    func save(apiKey: String, account: String) throws { items[account] = apiKey }
    func deleteAPIKey(account: String) throws { items[account] = nil }
}

/// Test de clé factice : jamais de vrai réseau dans un aperçu. La clé « refusee » est refusée.
private struct PreviewKeyValidator: SearchKeyValidating {
    let credentials: SearchKeyCredentials

    func validateKey() async throws -> SearchKeyValidationOutcome {
        try await Task.sleep(for: .seconds(1))
        if credentials.apiKey.value == "refusee" { throw WebSearchError.unauthorized }
        return .valid
    }
}

private func previewViewModel(storedKeys: [BYOKSearchSource]) -> SearchKeysViewModel {
    let items = Dictionary(uniqueKeysWithValues: storedKeys.map { ($0.keyAccount, "cle-apercu") })
    return SearchKeysViewModel(
        store: SearchKeyStore(keyStore: PreviewSearchKeychain(items: items)),
        makeValidator: { PreviewKeyValidator(credentials: $0) }
    )
}

#Preview("Aucune clé") {
    NavigationStack {
        SearchKeysView(viewModel: previewViewModel(storedKeys: []))
    }
}

#Preview("Clé Brave enregistrée — sombre") {
    NavigationStack {
        SearchKeysView(viewModel: previewViewModel(storedKeys: [.brave]))
    }
    .preferredColorScheme(.dark)
}
