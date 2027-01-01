//
//  MLXMemorySettingSection.swift
//  Triva
//
//  Mission K1 (2026-11-24).
//

import SwiftUI

/// Réglage « Autoriser plusieurs modèles en mémoire » de l'écran « Modèles MLX ».
///
/// Éteint (par défaut), Triva ne garde qu'UN modèle MLX en mémoire à la fois, essai compris : essayer un autre
/// modèle libère celui qui répond d'habitude, rechargé à la question suivante (voir `MLXProviderPool`). Allumé,
/// l'essai garde l'autre modèle en mémoire en plus. Composants système seulement, dans le `Form` de l'écran
/// (DESIGN.md : pas de verre dans un `Form`).
struct MLXMemorySettingSection: View {
    @Bindable var store: MLXModelSelectionStore

    /// Textes exposés pour les tests. Validés par Ben le 2027-01-01.
    static let title = String(localized: "Autoriser plusieurs modèles en mémoire", comment: "Interrupteur de l'écran Modèles MLX : permet de garder plusieurs modèles d'IA locaux chargés en mémoire en même temps. « Mémoire » = mémoire vive de l'appareil.")
    static let footer = String(localized: "Éteint, Triva garde un seul modèle en mémoire : en essayer un autre décharge celui que tu utilises, puis le recharge à ta prochaine question. Allumé, les deux restent en mémoire, ce qui peut ralentir ton appareil.", comment: "Pied de l'interrupteur « Autoriser plusieurs modèles en mémoire ». « Éteint » / « Allumé » = interrupteur désactivé / activé. « Celui que tu utilises » = le modèle d'IA local choisi pour répondre.")

    var body: some View {
        Section {
            Toggle(Self.title, isOn: $store.allowsMultipleModels)
                .accessibilityIdentifier("settings.mlxMultipleModels")
        } footer: {
            Text(Self.footer)
        }
    }
}

#Preview("Réglage éteint") {
    Form {
        MLXMemorySettingSection(store: MLXModelSelectionStore(userDefaults: UserDefaults(suiteName: "preview.mlxMemory") ?? .standard))
    }
    .formStyle(.grouped)
}
