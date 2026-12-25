//
//  ChatViewModel+Title.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation
import os

extension ChatViewModel {
    /// Titre IA encore à écrire pour une conversation tout juste créée (mission T1, correctifs F3).
    struct TitleRequest: Equatable {
        let question: String
        let conversationID: UUID
    }

    /// Après un échange (envoi ou relance) : jamais pendant la réponse, un modèle local n'a pas à partager sa file
    /// avec le titre ; jamais après une réponse arrêtée ou en échec.
    func startGeneratingTitle(afterAnswer answerID: UUID) {
        guard !Task.isCancelled, messages.first(where: { $0.id == answerID })?.status == .completed else { return }
        startGeneratingTitleIfNeeded()
    }

    /// Lance l'écriture du titre IA si une demande est en attente pour la conversation affichée. Jamais attendue :
    /// l'envoi ne dépend pas d'elle, et le titre provisoire (début de la question) reste en place tant qu'elle n'a
    /// rien rendu. Appelée seulement après une réponse COMPLÈTE (`startGeneratingTitle(afterAnswer:)`).
    ///
    /// La demande est gardée jusqu'à ce qu'un essai aille au bout (titre écrit ou refusé) : un essai annulé par la
    /// question suivante ou une relance (`runExchange`) est donc relancé après cet échange.
    func startGeneratingTitleIfNeeded() {
        guard titleTask == nil, let request = titleRequest, request.conversationID == currentConversationID,
              let titleGenerator, let historyStore else { return }
        let provisional = ConversationTitleBuilder.title(from: request.question)
        titleTask = Task { [weak self] in
            let title = await titleGenerator.generateTitle(for: request.question)
            guard !Task.isCancelled, let self else { return }
            titleTask = nil
            titleRequest = nil
            guard let title else { return }
            do {
                try historyStore.applyGeneratedTitle(title, toConversationWith: request.conversationID, replacing: provisional)
            } catch {
                Self.logger.error("Titre IA non enregistré : \(String(describing: error), privacy: .private)")
            }
        }
    }

    /// Annule l'écriture en cours. `forgetRequest` : plus de titre du tout (Stop, « Tout effacer », nouvelle
    /// conversation) ; sinon la demande reste pour être relancée après l'échange suivant.
    func cancelTitleGeneration(forgetRequest: Bool = false) {
        titleTask?.cancel()
        titleTask = nil
        if forgetRequest { titleRequest = nil }
    }
}
