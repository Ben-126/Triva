//
//  AnswerSpeaking.swift
//  Triva
//
//  Chantier 2.7 (mission D) : le point d'entrée « lire cette réponse à voix haute », partagé par le bouton
//  « Écouter » et par la lecture automatique (branchée dans `ChatView` par la mission C).
//
//  AUCUNE règle de décision ici : savoir SI la réponse doit être lue (réglage, question dictée, statut terminé,
//  VoiceOver, app au premier plan) est le travail d'`AutoReadPolicy`. Cette fonction lit, point.
//  Le texte lu part de `segments.tldr` + `segments.body` : jamais le raisonnement, jamais les sources, jamais la
//  mention « générée par IA » (décision de Ben du 26/11, voir `SpokenAnswerText`).
//

import Foundation

enum AnswerSpeaking {
    /// Forme de la fermeture donnée à la vue du chat : un message du fil -> `true` si une lecture a démarré.
    typealias Reader = @MainActor (ChatViewModel.Message) -> Bool

    /// La fermeture réelle (centre partagé de toute l'app). C'est celle que `ChatView` appelle pour la lecture
    /// automatique : `if AutoReadPolicy.shouldRead(…) { _ = AnswerSpeaking.readAloud(message) }`.
    static let readAloud: Reader = { message in read(message) }

    /// Lit la réponse d'un message assistant (TL;DR puis corps), en remplaçant toute lecture en cours.
    /// `false`, sans rien changer, si le message n'est pas une réponse ou n'a rien à lire.
    @discardableResult
    static func read(_ message: ChatViewModel.Message, using center: SpeechPlaybackCenter = .shared) -> Bool {
        guard message.role == .assistant else { return false }
        return center.play(answerID: message.id, tldr: message.segments.tldr, body: message.segments.body)
    }
}
