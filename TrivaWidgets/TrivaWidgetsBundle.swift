//
//  TrivaWidgetsBundle.swift
//  TrivaWidgets
//
//  Chantier 2.1 : point d'entrée de l'extension Widgets (S1). Mission C : widget « Recherche rapide » et commande
//  « Nouvelle question ». Chantier 2.7 (mission E) : commande « Question à la voix ». Mission D :
//  l'activité en direct d'une recherche (iPhone et iPad seulement).
//

import SwiftUI
import WidgetKit

@main
struct TrivaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        QuickSearchWidget()
        NewQuestionControl()
        VoiceQuestionControl()
        #if os(iOS)
        SearchLiveActivity()
        #endif
    }
}
