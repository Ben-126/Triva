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

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: TrivaWidgetKind.voiceQuestionControl) {
            ControlWidgetButton(action: OpenComposerIntent(target: Self.entry)) {
                Label("Question à la voix", systemImage: "mic")
            }
        }
        .displayName("Question à la voix Triva")
        .description("Ouvre Triva, prêt à écouter ta question.")
    }
}
