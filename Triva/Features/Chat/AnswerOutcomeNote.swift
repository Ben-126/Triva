//
//  AnswerOutcomeNote.swift
//  Triva
//
//  Mission W32 (08/12) : la mention sous une réponse qui n'a pas abouti, la même en direct et relue (conversation
//  rouverte, Bibliothèque, Handoff, détail d'un favori).
//

import Foundation

/// Mention sobre sous une réponse non aboutie : « Réponse interrompue » (mission M, texte existant) ou « Réponse
/// incomplète » (échec après un début de texte, W32). Pure, donc testable ; la vue la pose hors verre, en encre des
/// légendes (`ChatTranscriptRow.outcomeNote`, `FavoriteDetailView`).
nonisolated enum AnswerOutcomeNote: Sendable, Equatable {
    case interrupted
    case failed

    /// `hasBubble` : la bulle est dessinée. Un échec SANS rien d'écrit (hors connexion, erreur avant le flux) n'a pas de
    /// bulle : le bandeau d'erreur du fil l'explique déjà, une mention seule n'ajouterait rien. Une interruption, elle,
    /// garde sa mention même seule (mission M : question restée sans réponse).
    static func note(for state: MessageBubblePresentation.AnswerState, hasBubble: Bool) -> AnswerOutcomeNote? {
        switch state {
        case .interrupted: .interrupted
        case .failed: hasBubble ? .failed : nil
        case .streaming, .completed, .noReliableSources: nil
        }
    }

    /// Même règle pour une issue enregistrée (détail d'un favori, toujours avec du texte).
    static func note(for status: StoredAnswerStatus) -> AnswerOutcomeNote? {
        switch status {
        case .completed: nil
        case .interrupted: .interrupted
        case .failed: .failed
        }
    }

    /// Main actor : « Réponse interrompue » est rangée sur `ChatViewModel`.
    @MainActor var text: String {
        switch self {
        case .interrupted: ChatViewModel.interruptedAnswerMessage
        case .failed: Self.failedAnswerMessage
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .interrupted: "chat.answerInterrupted"
        case .failed: "chat.answerFailed"
        }
    }

    /// Validé par Ben le 2027-01-01.
    static let failedAnswerMessage = String(localized: "Réponse incomplète",
                                            comment: "Note sobre sous une réponse de l'IA coupée par une erreur (réseau, moteur d'IA) : le début déjà écrit reste affiché, la suite manque. Visible dans la conversation, rouverte depuis la Bibliothèque ou dans le détail d'un favori.")
}
