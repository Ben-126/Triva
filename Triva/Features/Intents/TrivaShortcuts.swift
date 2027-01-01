//
//  TrivaShortcuts.swift
//  Triva
//
//  Chantier 2.1 (mission A) : raccourcis proposés sans configuration (Raccourcis, Siri, Spotlight). Les phrases
//  ont été validées par Ben le 2027-01-01. Une phrase ne peut pas contenir de texte libre : seulement le nom de l'app.
//
//  Chantier 2.6 (traduction). Notes pour les traducteurs, car une phrase Siri ne porte pas de `comment:` :
//  - `\(.applicationName)` devient `${applicationName}` dans le catalogue (`AppShortcuts.xcstrings`) et doit rester
//    tel quel dans CHAQUE phrase traduite : le système y met « Triva ».
//  - Ce sont des phrases DITES à voix haute à Siri : courtes, naturelles, à l'impératif, avec le tutoiement.
//  - Les deux phrases du premier raccourci sont deux façons de dire la même chose ; la traduction garde deux
//    valeurs, dans le même ordre.
//  - Chaque `shortTitle` est le nom court du raccourci dans l'app Raccourcis et Spotlight (pas une phrase dite).
//

import AppIntents

nonisolated struct TrivaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskTrivaIntent(),
            phrases: [
                "Demande à \(.applicationName)",
                "Pose une question à \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "Poser une question",
                comment: "Nom court du raccourci Siri et Raccourcis qui pose une question à Triva sans ouvrir l'app. Verbe à l'infinitif."
            ),
            systemImageName: "questionmark.bubble"
        )
        AppShortcut(
            intent: OpenComposerIntent(target: .keyboard),
            phrases: [
                "Nouvelle recherche dans \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "Nouvelle recherche",
                comment: "Ouvre une barre de saisie vide pour une nouvelle recherche. Usages : menu Fichier (Mac, iPad), entrée du menu du Dock (Mac), titre d'une fenêtre sans conversation, raccourci Siri et Raccourcis. Une seule traduction pour tous."
            ),
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: OpenComposerIntent(target: .voice),
            phrases: [
                "Question à la voix dans \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "Question à la voix",
                comment: "Ouvre Triva et démarre la dictée d'une question. Sert de libellé de la commande du Centre de contrôle et du bouton Action, et de nom court du raccourci Siri et Raccourcis."
            ),
            systemImageName: "mic"
        )
        AppShortcut(
            intent: SearchHistoryIntent(),
            phrases: [
                "Cherche dans l'historique de \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "Chercher dans l'historique",
                comment: "Cherche parmi les conversations passées de Triva. Sert de nom court du raccourci Siri et Raccourcis et de nom de l'action. Verbe à l'infinitif."
            ),
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenConversationIntent(),
            phrases: [
                "Ouvre une conversation \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "Ouvrir une conversation",
                comment: "Ouvre une conversation passée dans Triva. Sert de nom court du raccourci Siri et Raccourcis et de nom de l'action. Verbe à l'infinitif."
            ),
            systemImageName: "clock"
        )
    }
}
