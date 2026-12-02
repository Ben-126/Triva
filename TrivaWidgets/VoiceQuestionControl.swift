//
//  VoiceQuestionControl.swift
//  TrivaWidgets
//
//  Chantier 2.1 (mission C) puis 2.7 (mission E) : la commande « Question à la voix » (Centre de contrôle, bouton
//  Action). Ouvre Triva sur une recherche neuve ET démarre la dictée ; n'envoie jamais rien. Branchée en 2.7 :
//  cas `.voice` de `ComposerEntryAppEnum`, drapeau `TrivaFeatureFlags.voiceInput` à `true`, présente dans
//  `TrivaWidgetsBundle`.
//

import AppIntents
import SwiftUI
import WidgetKit

struct VoiceQuestionControl: ControlWidget {
    /// Mode de saisie demandé : la voix.
    private static let entry: ComposerEntryAppEnum = .voice

    /// Libellé de la commande : on dicte sa question au lieu de l'écrire.
    private static let title = LocalizedStringResource("Question à la voix", comment: "Libellé de la commande du Centre de contrôle et du bouton Action : ouvre Triva et démarre la dictée de la question.")

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: TrivaWidgetKind.voiceQuestionControl) {
            ControlWidgetButton(action: OpenComposerIntent(target: Self.entry)) {
                Label(Self.title, systemImage: "mic")
            }
        }
        .displayName(LocalizedStringResource("Question à la voix Triva", comment: "Nom de la commande dans la galerie du Centre de contrôle : ouvre Triva et démarre la dictée. « Triva » est le nom de l'app et ne se traduit pas."))
        .description("Ouvre Triva, prêt à écouter ta question.")
    }
}
