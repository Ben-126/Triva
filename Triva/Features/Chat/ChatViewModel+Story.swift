//
//  ChatViewModel+Story.swift
//  Triva
//
//  La réponse écrite par Ben à « Pourquoi Triva existe ? » (`TrivaStory`) : aucun moteur, aucune recherche,
//  aucun réseau. Elle apparaît par petits morceaux, comme une réponse ordinaire, puis s'enregistre comme elle.
//

import Foundation

extension ChatViewModel {
    /// `true` si cet envoi reçoit le texte de Ben : la question seule, sans fichier ni image dans la conversation.
    func answersWithStory(_ question: String) -> Bool {
        TrivaStory.isQuestion(question, hasAttachments: !attachmentController.attachments.isEmpty)
    }

    /// Même règle pour un envoi pas encore parti (relances comprises) : rien n'ira à une IA, rien à consentir.
    func answersWithStory(_ action: PendingSendAction) -> Bool {
        switch action {
        case .send(let query): answersWithStory(query)
        case .suggestion(let suggestion): answersWithStory(suggestion)
        case .retryInQuickMode(let messageID), .retryInterrupted(let messageID):
            messages.firstIndex { $0.id == messageID }
                .flatMap { precedingQuestion(beforeIndex: $0) }
                .map(answersWithStory) ?? false
        case .regenerateWithReadPages, .retryAfterOffline: false
        }
    }

    /// Le texte est fixe : le brouillon le porte en entier dès le départ, et un Stop (ou une nouvelle
    /// conversation) l'affiche et l'enregistre entier plutôt qu'un morceau.
    func tellStory(_ exchange: Exchange, into answer: inout AnswerDraft) async {
        answer.text = TrivaStory.answer
        answer.isComplete = true
        answer.status = .completed
        updateMessage(id: exchange.answerID) { $0.generationStage = .writing }
        var shown = ""
        for word in TrivaStory.answer.split(separator: " ", omittingEmptySubsequences: false) {
            shown += shown.isEmpty ? String(word) : " \(word)"
            let date = now()
            updateMessage(id: exchange.answerID) { $0.apply(snapshot: shown, at: date) }
            try? await Task.sleep(for: storyRevealStep)
            if Task.isCancelled { break }
        }
        let date = now()
        updateMessage(id: exchange.answerID) { $0.apply(snapshot: TrivaStory.answer, at: date) }
        finishAnswer(exchange.answerID, as: .completed)
    }
}
