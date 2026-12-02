//
//  DictatedAnswerReading.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §2 « Lecture automatique » : décision, à chaque changement d'état du dernier message,
//  de lire la réponse d'une question dictée, de l'attendre ou de l'oublier. S'appuie sur `AutoReadPolicy` (mission B).
//  Une réponse qui n'a pas abouti est oubliée : elle ne sera jamais lue plus tard.
//

import Foundation

nonisolated enum DictatedAnswerReading {

    enum Decision: Equatable, Sendable {
        /// Ce message n'est pas la réponse attendue.
        case ignore
        /// La réponse est attendue mais pas terminée.
        case wait
        /// Terminée sans qu'on doive la lire : on oublie l'attente.
        case discard
        case read
    }

    static func decide(
        pendingAnswerID: UUID?,
        answerID: UUID,
        isAssistant: Bool,
        status: ChatViewModel.Message.Status,
        setting: Bool,
        isVoiceOverRunning: Bool,
        isSceneActive: Bool
    ) -> Decision {
        guard isAssistant, let pendingAnswerID, pendingAnswerID == answerID else { return .ignore }
        if case .streaming = status { return .wait }
        let shouldRead = AutoReadPolicy.shouldRead(
            setting: setting, wasDictated: true, status: status,
            isVoiceOverRunning: isVoiceOverRunning, isSceneActive: isSceneActive
        )
        return shouldRead ? .read : .discard
    }
}
