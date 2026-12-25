//
//  LinkConfirmationSheet.swift
//  Triva
//
//  Lot cyber C5, M1-1.
//

import SwiftUI

extension EnvironmentValues {
    /// Sites autorisés de l'app. `nil` (aperçus) : chaque lien hors sources est confirmé.
    @Entry var trustedSites: (any TrustedSiteRemembering)? = nil
}

/// Demande l'accord avant d'ouvrir un lien hors sources : domaine en avant, adresse COMPLÈTE en dessous.
///
/// Une feuille et pas une alerte : la longueur de l'adresse est choisie par celui qui a piégé la page, et
/// l'alerte du Mac grandit avec son texte, boutons hors de l'écran (mesuré : 1 750 points pour 6 000
/// caractères). Ici le texte défile et les boutons restent en place.
struct LinkConfirmationSheet: View {
    let confirmation: ExternalLinkConfirmation
    /// L'appelant ouvre l'adresse une fois la feuille FERMÉE : ouvert tout de suite, Safari intégré se
    /// poserait sur elle et partirait avec.
    let onConfirm: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                details
            }
            buttons
        }
        .padding(20)
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(width: 400, height: 320)
        #endif
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title)
                .font(.headline)
            Text(verbatim: confirmation.domain)
                .font(.title3.weight(.semibold))
                .accessibilityIdentifier("link.domain")
            Text(verbatim: note)
                .font(.footnote)
                .foregroundStyle(MessageBubbleView.legendStyle)
            Text(verbatim: confirmation.url.absoluteString)
                .font(.footnote)
                .textSelection(.enabled)
                .accessibilityIdentifier("link.address")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text("Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif.")
                }
                .buttonStyle(.glass)
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    Text("Ouvrir", comment: "Feuille de confirmation d'un lien d'une réponse qui ne vient pas des sources : ouvre l'adresse montrée. Verbe à l'infinitif.")
                }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("link.open")
            }
        }
    }

    private var title: String {
        switch confirmation.kind {
        case .web:
            String(localized: "Ouvrir ce lien ?",
                   comment: "Titre de la feuille de confirmation d'un lien web d'une réponse qui ne vient pas des sources. Le domaine et l'adresse complète suivent.")
        case .mail:
            String(localized: "Écrire à cette adresse ?",
                   comment: "Titre de la feuille de confirmation d'un lien de courriel (mailto) d'une réponse. Le domaine et l'adresse complète suivent.")
        }
    }

    private var note: String {
        switch confirmation.kind {
        case .web:
            String(localized: "Ce lien ne vient pas des sources de la réponse. Vérifie son adresse avant de l'ouvrir.",
                   comment: "Feuille de confirmation d'un lien web : avertit que l'adresse ne fait pas partie des sources affichées sous la réponse.")
        case .mail:
            String(localized: "Le sujet et le message préremplis sont retirés. Vérifie l'adresse avant d'écrire.",
                   comment: "Feuille de confirmation d'un lien de courriel : le sujet et le corps écrits dans le lien ne sont pas repris dans l'app de courriel.")
        }
    }
}

#Preview("Lien hors sources") {
    LinkConfirmationSheet(
        confirmation: ExternalLinkConfirmation(
            kind: .web,
            url: URL(string: "https://exemple.example/page?donnees=abc")!,
            domain: "exemple.example"
        ),
        onConfirm: {}
    )
}
