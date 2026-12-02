//
//  AppleIntelligenceModelChoice.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import SwiftUI

/// Textes du choix « cloud privé d'Apple / sur l'appareil » (mission A4), partagés par l'écran de
/// choix du moteur et les Réglages : une seule rédaction, testée, que Ben valide une fois.
///
/// Ce qu'ils affirment est vérifié dans la documentation d'Apple (2026-11-11) : le cloud privé a
/// un contexte quatre à huit fois plus grand (« plus puissant »), Apple n'y conserve jamais les
/// demandes (WWDC26 session 319) ; le modèle sur l'appareil marche hors connexion et rien ne
/// sort. Aucun de ces textes n'apparaît tant que le cloud n'est pas proposé
/// (`PrivateCloudStatus.isOffered`).
nonisolated enum AppleIntelligenceModelCopy {
    /// Libellé complet (Réglages).
    static func title(for kind: AppleIntelligenceModelKind) -> String {
        switch kind {
        case .privateCloud:
            String(localized: "Cloud privé d'Apple", comment: "Option du modèle d'Apple Intelligence (libellé complet, dans les Réglages) : le cloud privé d'Apple (Private Cloud Compute), plus puissant, où Apple ne conserve rien.")
        case .onDevice:
            String(localized: "Sur l'appareil", comment: "Option du modèle d'Apple Intelligence : le modèle tourne sur l'appareil, sans Internet (libellé complet dans les Réglages, libellé court dans le sélecteur du choix du moteur).")
        }
    }

    /// Libellé court (sélecteur segmenté de l'écran de choix).
    static func shortTitle(for kind: AppleIntelligenceModelKind) -> String {
        switch kind {
        case .privateCloud:
            String(localized: "Cloud privé", comment: "Option du modèle d'Apple Intelligence (libellé court, dans le sélecteur du choix du moteur) : le cloud privé d'Apple (Private Cloud Compute).")
        case .onDevice:
            String(localized: "Sur l'appareil", comment: "Option du modèle d'Apple Intelligence : le modèle tourne sur l'appareil, sans Internet (libellé complet dans les Réglages, libellé court dans le sélecteur du choix du moteur).")
        }
    }

    /// Une phrase par option.
    static func detail(for kind: AppleIntelligenceModelKind) -> String {
        switch kind {
        case .privateCloud:
            String(localized: "Plus puissant. Protégé par Apple : rien n'est conservé.", comment: "Phrase qui décrit l'option « Cloud privé d'Apple » du modèle d'Apple Intelligence (Réglages).")
        case .onDevice:
            String(localized: "Marche sans Internet. Rien ne quitte ton appareil.", comment: "Phrase qui décrit l'option « Sur l'appareil » du modèle d'Apple Intelligence (Réglages).")
        }
    }

    /// Les deux options en deux phrases, sous le sélecteur de l'écran de choix.
    static let comparison = String(
        localized: "Cloud privé : plus puissant, protégé par Apple, rien n'est conservé. Sur l'appareil : marche sans Internet, rien ne quitte ton appareil.",
        comment: "Deux phrases sous le sélecteur du choix du moteur : elles comparent les options « Cloud privé » et « Sur l'appareil » du modèle d'Apple Intelligence. Les deux libellés qui précèdent les deux-points sont ceux du sélecteur."
    )

    /// Pied de section des Réglages : le repli automatique, dit une fois.
    static let fallbackNote = String(
        localized: "Sans connexion, ou une fois la limite du jour atteinte, Triva répond sur l'appareil.",
        comment: "Pied de section des Réglages : quand le cloud privé d'Apple n'est pas joignable ou que la limite quotidienne d'Apple est atteinte, l'app bascule sur le modèle de l'appareil. « Triva » est le nom de l'app."
    )

    /// Sous-titre de la carte Apple Intelligence quand le cloud est proposé : « sur l'appareil »
    /// n'y serait plus vrai pour tout le monde.
    static let engineCardSubtitle = String(
        localized: "Gratuit. Nécessite un appareil compatible avec Apple Intelligence activé.",
        comment: "Description de la carte « Apple Intelligence » dans le choix du moteur d'IA quand le cloud privé d'Apple est proposé : gratuit, demande un appareil compatible. « Apple Intelligence » est un nom propre."
    )
}

/// Sélecteur segmenté de l'écran de choix du moteur, sous la carte Apple Intelligence. Contrôle
/// système, sans verre : DESIGN.md réserve le verre aux barres, badges et cartes.
struct AppleIntelligenceModelSegmentedChoice: View {
    @Binding var selection: AppleIntelligenceModelKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(selection: $selection) {
                ForEach(AppleIntelligenceModelKind.allCases, id: \.self) { kind in
                    Text(AppleIntelligenceModelCopy.shortTitle(for: kind)).tag(kind)
                }
            } label: {
                Text("Modèle d'Apple Intelligence", comment: "Libellé VoiceOver (non affiché à l'écran) du sélecteur qui choisit où tourne le modèle d'Apple Intelligence : cloud privé d'Apple ou modèle sur l'appareil. « Apple Intelligence » ne se traduit pas.")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("engine.appleModelPicker")

            Text(AppleIntelligenceModelCopy.comparison)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
    }
}

#Preview("Choix du modèle Apple") {
    @Previewable @State var selection = AppleIntelligenceModelKind.privateCloud
    AppleIntelligenceModelSegmentedChoice(selection: $selection)
        .padding(.vertical, 20)
}
