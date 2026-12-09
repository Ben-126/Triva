//
//  ChatViewModel+Title.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation
import os

extension ChatViewModel {
    /// Lance l'écriture du titre IA d'une conversation tout juste créée (mission T1). Jamais attendue :
    /// l'envoi ne dépend pas d'elle, et le titre provisoire (début de la question) reste en place
    /// tant qu'elle n'a rien rendu. Un seul essai, borné par le délai du générateur.
    func startGeneratingTitle(question: String, conversationID: UUID) {
        guard let titleGenerator, let historyStore else { return }
        let provisional = ConversationTitleBuilder.title(from: question)
        Task { [weak self] in
            guard let title = await titleGenerator.generateTitle(for: question) else { return }
            guard self != nil else { return }
            do {
                try historyStore.applyGeneratedTitle(title, toConversationWith: conversationID, replacing: provisional)
            } catch {
                Self.logger.error("Titre IA non enregistré : \(String(describing: error), privacy: .public)")
            }
        }
    }
}
