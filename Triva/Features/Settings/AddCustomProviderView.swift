//
//  AddCustomProviderView.swift
//  Triva
//
//  Created by ben podrojsky on 05/09/2026.
//

import SwiftUI

/// Formulaire d'ajout d'un fournisseur BYOK "personnalisé" (0.6 élargi) :
/// n'importe quel fournisseur compatible OpenAI non couvert par
/// `CloudProviderCatalog` — l'utilisateur saisit lui-même son nom, l'URL de
/// base de son API et le nom du modèle. La clé API se configure ensuite sur
/// `ProviderAPIKeyEntryView`, une fois l'entrée créée (même flux de
/// validation avant sauvegarde que les autres fournisseurs).
struct AddCustomProviderView: View {
    let customStore: CustomProviderStore
    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var baseURLText: String = ""
    @State private var model: String = ""
    @State private var errorMessage: String?

    private var isValid: Bool {
        !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && URL(string: baseURLText)?.scheme == "https"
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    GlassEffectContainer(spacing: 20) {
                        VStack(alignment: .leading, spacing: 20) {
                            TextField("Nom (ex. Mon LLM)", text: $displayName)
                                .padding(16)
                                .glassEffect(.regular, in: .rect(cornerRadius: 20))

                            TextField("URL de base (ex. https://api.exemple.com/v1)", text: $baseURLText)
                                .autocorrectionDisabled()
                                .padding(16)
                                .glassEffect(.regular, in: .rect(cornerRadius: 20))

                            TextField("Nom du modèle", text: $model)
                                .autocorrectionDisabled()
                                .padding(16)
                                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
            }
            .navigationTitle(Text("Fournisseur personnalisé", comment: "Fournisseur d'IA qui n'est pas dans la liste : « personnalisé » = ajouté par l'utilisateur. Sert de bouton qui ouvre le formulaire d'ajout et de titre de la feuille d'ajout."))
            #if os(iOS)
            // Grand titre, sous Annuler / Ajouter : en titre de barre, « Proveedor personalizado » était coupé
            // entre les deux boutons (captures Duo, 08/12).
            .navigationBarTitleDisplayMode(.large)
            #endif
            .macSheetTitleBar(String(localized: "Fournisseur personnalisé", comment: "Fournisseur d'IA qui n'est pas dans la liste : « personnalisé » = ajouté par l'utilisateur. Sert de bouton qui ouvre le formulaire d'ajout et de titre de la feuille d'ajout."))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Text("Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif.")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: {
                        Text("Ajouter", comment: "Bouton de validation d'un formulaire d'ajout dans les Réglages de Triva. Deux usages : ajoute l'instance SearXNG dont l'adresse vient d'être saisie, ou enregistre le nouveau fournisseur d'IA personnalisé. Verbe à l'infinitif.")
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private func save() {
        guard let url = URL(string: baseURLText), url.scheme == "https" else {
            errorMessage = String(
                localized: "URL invalide. Utilisez une adresse https://.",
                comment: "Erreur du formulaire d'ajout d'un fournisseur : l'adresse saisie n'est pas une URL https. « https:// » ne se traduit pas."
            )
            announce(error: errorMessage!)
            return
        }
        customStore.add(
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            baseURL: url,
            model: model.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        dismiss()
    }

    /// Poste une annonce VoiceOver proactive : sans ça, un utilisateur en
    /// VoiceOver n'a aucun moyen de savoir que la validation vient d'échouer
    /// tant qu'il ne réexplore pas l'écran (même pattern que
    /// ProviderAPIKeyEntryView.announce(error:)).
    private func announce(error description: String) {
        AccessibilityNotification.Announcement(
            String(
                localized: "Erreur : \(description)",
                comment: "Annonce VoiceOver ou bandeau d'erreur ; %@ = explication de l'erreur, déjà traduite. Quatre usages : échec de validation d'une clé API, erreur de validation, erreur à l'ajout d'une instance SearXNG, bandeau d'erreur sous la conversation."
            )
        ).post()
    }
}

#Preview {
    AddCustomProviderView(customStore: CustomProviderStore())
}
