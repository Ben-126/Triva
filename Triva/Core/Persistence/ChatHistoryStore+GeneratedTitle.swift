//
//  ChatHistoryStore+GeneratedTitle.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation

extension ChatHistoryStore {
    /// Remplace le titre provisoire d'une conversation par un titre écrit par une IA (mission T1).
    ///
    /// N'écrit que si la conversation existe encore ET porte toujours `provisionalTitle` : un
    /// renommage de l'utilisateur pendant l'écriture du titre gagne toujours. Ne touche PAS à
    /// `updatedAt` (réécrire un titre n'est pas une activité : la conversation ne remonte pas
    /// dans la Bibliothèque). L'enregistrement incrémente `revision`, ce qui met à jour
    /// l'historique, Spotlight, le widget et Handoff par les chemins existants
    /// (`SystemIntegrations.historyDidChange`). Renvoie `true` si le titre a été remplacé.
    @discardableResult
    func applyGeneratedTitle(_ title: String, toConversationWith id: UUID, replacing provisionalTitle: String) throws -> Bool {
        guard let conversation = try conversation(with: id), conversation.title == provisionalTitle else {
            return false
        }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned != conversation.title else { return false }
        conversation.title = cleaned
        try save(operation: "titre généré d'une conversation")
        return true
    }
}
