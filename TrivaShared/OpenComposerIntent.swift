//
//  OpenComposerIntent.swift
//  TrivaShared
//
//  Chantier 2.1 (mission A) : « Ouvrir une nouvelle recherche » (Raccourcis, Siri, bouton Action, Centre de
//  contrôle). Compilé dans l'app ET dans l'extension Widgets (la commande l'utilise) : rien d'ici ne doit
//  nommer un type de l'app. L'intent ne fait que NAVIGUER : il n'envoie jamais une question.
//

import AppIntents
import Foundation

/// Mode de saisie proposé par l'intent : le clavier (2.1) ou la voix (2.7, « Question à la voix »).
nonisolated enum ComposerEntryAppEnum: String, AppEnum {
    case keyboard
    case voice

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Mode de saisie")
    }

    static var caseDisplayRepresentations: [ComposerEntryAppEnum: DisplayRepresentation] {
        [
            .keyboard: DisplayRepresentation(title: "Clavier"),
            .voice: DisplayRepresentation(title: "Voix"),
        ]
    }

    /// Le mode de saisie correspondant dans les routes.
    var kind: ComposerEntryKind {
        switch self {
        case .keyboard: .keyboard
        case .voice: .voice
        }
    }
}

struct OpenComposerIntent: OpenIntent {
    static var title: LocalizedStringResource { "Ouvrir une nouvelle recherche" }
    static var description: IntentDescription {
        IntentDescription("Ouvre Triva sur une nouvelle recherche, prête à écrire.")
    }

    /// Fixé dans l'app : la navigation s'exécute là où vivent les fenêtres (jamais dans une extension).
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    /// Valeur par défaut : sans elle, Raccourcis et Siri demanderaient quel mode choisir à chaque fois.
    @Parameter(title: "Saisie", default: .keyboard)
    var target: ComposerEntryAppEnum

    init() {}

    init(target: ComposerEntryAppEnum) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        let kind = target.kind
        await SystemRouteDispatcher.shared.submit(.newQuestion(kind))
        return .result()
    }
}
