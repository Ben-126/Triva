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
            comment: "Nom de l'action Raccourcis et Siri qui ouvre une conversation passée dans Triva. Verbe à l'infinitif."
        )
    }
    static var description: IntentDescription {
        IntentDescription("Ouvre une conversation de ton historique dans Triva.")
    }

    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    /// Ouvrir une conversation de l'historique demande un appareil déverrouillé (mission X1, S1).
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(
        title: LocalizedStringResource("Conversation", comment: "Nom du paramètre de l'action « Ouvrir une conversation » : la conversation à ouvrir. Nom commun."),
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
