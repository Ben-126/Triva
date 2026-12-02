//
//  CloudSyncSection.swift
//  Triva
//
//  Chantier 2.3 (mission K3) : section « iCloud » des Réglages. CACHÉE tant que l'app n'a pas de conteneur
//  CloudKit (`CloudSyncConfiguration.containerIdentifier == nil`, compte Apple gratuit) : `SettingsView` ne la
//  construit pas, donc aucun contrôleur ni aucune base n'est touché.
//
//  Composants système (`Form`, `Toggle`, `confirmationDialog`), texte hors verre, aucune icône : comme
//  `SystemIntegrationsSection` (DESIGN.md). Tous les textes sont « à valider par Ben » (`CloudSyncSectionPresentation`).
//

import SwiftUI

struct CloudSyncSection: View {
    @State private var model: CloudSyncSectionModel
    @State private var isConfirmingStop = false

    init(model: CloudSyncSectionModel) {
        _model = State(initialValue: model)
    }

    /// Section de l'app : contrôleur et moniteur partagés. À n'appeler que si `isVisible` (voir `SettingsView`).
    init() {
        self.init(model: CloudSyncSectionModel(controller: CloudSyncController.shared, monitor: .shared))
    }

    var body: some View {
        Section {
            Toggle(isOn: toggleBinding) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(CloudSyncSectionPresentation.toggleTitle)
                    Text(CloudSyncSectionPresentation.toggleDetail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(model.isChanging)
            .accessibilityIdentifier("settings.icloud.sync")
            .confirmationDialog(
                CloudSyncSectionPresentation.stopConfirmationTitle,
                isPresented: $isConfirmingStop,
                titleVisibility: .visible
            ) {
                Button(CloudSyncSectionPresentation.stopButton) {
                    Task { await model.setEnabled(false) }
                }
                Button(role: .cancel) {} label: {
                    Text("Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif.")
                }
            } message: {
                Text(CloudSyncSectionPresentation.stopConfirmationMessage)
            }
        } header: {
            Text(CloudSyncSectionPresentation.header)
        } footer: {
            if let footer = model.footerText {
                Text(footer)
            }
        }
    }

    /// Allumer : tout de suite. Éteindre : après confirmation, le réglage reste allumé tant que l'utilisateur n'a pas confirmé.
    private var toggleBinding: Binding<Bool> {
        Binding(
            get: { model.isEnabled },
            set: { wantsOn in
                if wantsOn {
                    Task { await model.setEnabled(true) }
                } else {
                    isConfirmingStop = true
                }
            }
        )
    }
}
