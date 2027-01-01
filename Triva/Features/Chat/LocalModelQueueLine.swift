//
//  LocalModelQueueLine.swift
//  Triva
//
//  Created by ben podrojsky on 19/11/2026.
//

import SwiftUI

/// Ligne d'état de l'écran de recherche quand le modèle local MLX est déjà utilisé (une autre fenêtre, Siri ou Raccourcis)
/// (chantier 2.2, mission M3) : la question de cette fenêtre est en file, elle part juste après.
/// Sans elle, la fenêtre semblait figée. Même forme que `OfflineStatusLine` (DESIGN.md : SF Symbol,
/// couleur sémantique, texte en `.primary` car c'est l'information principale de la ligne).
struct LocalModelQueueLine: View {
    /// Texte neutre (X2, validé par Ben le 2027-01-01) : le modèle peut aussi être occupé par Siri ou Raccourcis, sans aucune
    /// autre fenêtre.
    static let text = String(localized: "Le modèle local est déjà utilisé. Ta question part juste après.", comment: "Ligne d'état sous le champ de question : le modèle d'IA local (MLX) est occupé par une autre fenêtre, Siri ou Raccourcis ; la question est mise en file et part ensuite.")

    var body: some View {
        Label(Self.text, systemImage: "hourglass")
            .font(.footnote)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("search.localModelQueue")
    }
}

#Preview {
    LocalModelQueueLine()
        .padding()
}
