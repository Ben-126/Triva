//
//  SearchHistoryIntent.swift
//  Triva
//
//  Chantier 2.1 (mission B) : « Chercher dans l'historique » (Raccourcis, Siri). Rend des conversations (titre et
//  date) : jamais le texte des réponses.
//

import AppIntents
import Foundation

struct SearchHistoryIntent: AppIntent {
    static var title: LocalizedStringResource {
        LocalizedStringResource(
            "Chercher dans l'historique",
            comment: "Cherche parmi les conversations passées de Triva. Sert de nom court du raccourci Siri et Raccourcis et de nom de l'action. Verbe à l'infinitif."
        )
    }
    static var description: IntentDescription {
        IntentDescription(LocalizedStringResource("Retrouve des conversations de ton historique Triva.", comment: "Description de l'action Raccourcis « Chercher dans l'historique », affichée dans l'app Raccourcis. Tutoiement. « Triva » est le nom de l'app : ne pas le traduire."))
    }

    static var supportedModes: IntentModes { .background }
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    /// La recherche porte sur le TEXTE des messages et rend des titres : sur un téléphone verrouillé, elle servirait
    /// d'oracle sur le contenu de l'historique. Siri demande donc de déverrouiller (mission X1, S1).
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(
        title: LocalizedStringResource("Recherche", comment: "Nom commun, pas un verbe. Trois usages : destination où l'on pose des questions à Triva (barre latérale, onglets, menu Aller), paramètre de l'action « Chercher dans l'historique » (le texte à chercher), titre de section des Réglages (où partent les recherches web : clés de recherche, instances)."),
        requestValueDialog: IntentDialog(LocalizedStringResource("Que veux-tu retrouver ?", comment: "Question posée par Siri pour savoir quel texte chercher dans l'historique des conversations. Tutoiement."))
    )
    var query: String

    @Dependency var services: TrivaAppServices

    init() {}

    init(query: String) {
        self.query = query
    }

    /// Les conversations dont le titre ou le texte contient `query` (20 au plus, les plus récentes d'abord) ;
    /// une recherche vide ne trouve rien.
    @MainActor
    static func search(_ query: String, in store: ChatHistoryStore) throws -> [ConversationEntity] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return try ConversationQuery.entities(matching: trimmed, in: store)
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[ConversationEntity]> & ProvidesDialog {
        let found = try Self.search(query, in: services.stores.chatHistory)
        let dialog = SearchHistoryDialog.text(count: found.count, limit: ConversationQuery.searchLimit)
        return .result(value: found, dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
    }
}

/// Phrase lue par Siri après une recherche dans l'historique (textes validés par Ben le 2027-01-01). Logique pure.
nonisolated enum SearchHistoryDialog {
    static func text(count: Int, limit: Int) -> String {
        switch count {
        case ..<1:
            String(localized: "Aucune conversation trouvée.", comment: "Phrase lue par Siri : la recherche dans l'historique n'a rien trouvé.")
        case 1:
            String(localized: "Une conversation trouvée.", comment: "Phrase lue par Siri : la recherche dans l'historique a trouvé exactement une conversation.")
        // Limite atteinte : il y en a peut-être d'autres, le nombre n'est pas un total.
        case limit...:
            String(
                localized: "Voici les \(limit) conversations les plus récentes qui correspondent.",
                comment: "Phrase lue par Siri : il y a plus de résultats que la limite. %lld est le nombre maximal de conversations rendues."
            )
        default:
            String(localized: "\(count) conversations trouvées.", comment: "Phrase lue par Siri : %lld est le nombre de conversations trouvées (au moins 2).")
        }
    }
}

