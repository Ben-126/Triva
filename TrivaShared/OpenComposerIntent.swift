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
        TypeDisplayRepresentation(name: LocalizedStringResource("Mode de saisie", comment: "Nom du paramètre qui choisit comment on commence la question : au clavier ou à la voix (Raccourcis, Siri)."))
    }

    static var caseDisplayRepresentations: [ComposerEntryAppEnum: DisplayRepresentation] {
        [
            .keyboard: DisplayRepresentation(title: LocalizedStringResource("Clavier", comment: "Mode de saisie d'une nouvelle question : on écrit au clavier.")),
            .voice: DisplayRepresentation(title: LocalizedStringResource("Voix", comment: "Nom commun. Deux usages : mode de saisie d'une nouvelle question (on dicte à la voix) et titre de la section des Réglages sur la dictée de la question et la lecture à voix haute des réponses.")),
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
    static var title: LocalizedStringResource {
        LocalizedStringResource("Ouvrir une nouvelle recherche", comment: "Nom de l'action Raccourcis, Siri et bouton Action qui ouvre Triva sur une recherche vide.")
    }
    static var description: IntentDescription {
        IntentDescription(LocalizedStringResource("Ouvre Triva sur une nouvelle recherche, prête à écrire.", comment: "Description de l'action Raccourcis « Ouvrir une nouvelle recherche », affichée dans l'app Raccourcis. Tutoiement. « Triva » est le nom de l'app : ne pas le traduire."))
    }

    /// Fixé dans l'app : la navigation s'exécute là où vivent les fenêtres (jamais dans une extension).
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    /// Valeur par défaut : sans elle, Raccourcis et Siri demanderaient quel mode choisir à chaque fois.
    @Parameter(title: LocalizedStringResource("Saisie", comment: "Nom du paramètre de l'action « Ouvrir une nouvelle recherche » : le mode de saisie (clavier ou voix)."), default: .keyboard)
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
