//
//  OpenConversationIntent.swift
//  Triva
//
//  Chantier 2.1 (mission A) : « Ouvrir une conversation » (Raccourcis, Siri, résultat Spotlight). Ne fait que
//  naviguer.
//

import AppIntents
import Foundation

struct OpenConversationIntent: OpenIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource(
            "Ouvrir une conversation",
            comment: "Ouvre une conversation passée dans Triva. Sert de nom court du raccourci Siri et Raccourcis et de nom de l'action. Verbe à l'infinitif."
        )
    }
    static var description: IntentDescription {
        IntentDescription(LocalizedStringResource("Ouvre une conversation de ton historique dans Triva.", comment: "Description de l'action Raccourcis « Ouvrir une conversation », affichée dans l'app Raccourcis. Tutoiement. « Triva » est le nom de l'app : ne pas le traduire."))
    }

    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    /// Ouvrir une conversation de l'historique demande un appareil déverrouillé (mission X1, S1).
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(
        title: LocalizedStringResource("Conversation", comment: "Nom commun. Trois usages : paramètre de l'action « Ouvrir une conversation » (la conversation à ouvrir), type « conversation » dans Raccourcis et Siri (une discussion passée avec Triva), titre d'un menu de la barre de menus (Mac, iPad) qui regroupe les commandes de la conversation en cours."),
        requestValueDialog: IntentDialog(LocalizedStringResource("Quelle conversation ouvrir ?", comment: "Question posée par Siri pour savoir quelle conversation ouvrir. Tutoiement non nécessaire : formulation neutre."))
    )
    var target: ConversationEntity

    init() {}

    init(target: ConversationEntity) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        let id = target.id
        await SystemRouteDispatcher.shared.submit(.conversation(id))
        return .result()
    }
}
