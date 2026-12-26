//
//  RepeatedAnswerGuard.swift
//  Triva
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation

/// Filet contre une réponse recopiée : un petit modèle rend parfois, mot pour mot, sa réponse précédente (vu 4 fois
/// de suite sur l'iPhone de Ben, 26/12/2026), malgré la consigne qui l'interdit. On relance alors UNE fois : sans cette
/// réponse dans l'historique, ou, s'il fallait la transformer (« Traduis ta réponse »), avec elle seule.
///
/// Le texte est retenu tant qu'il n'est que le début de la réponse précédente : l'écran ne montre jamais une réponse
/// qui serait ensuite remplacée. Dès qu'il s'en écarte, le flux reprend normalement.
nonisolated struct RepeatedAnswerGuard: Sendable {
    /// En dessous (en lettres), deux réponses égales sont normales : « Oui. », « Bonjour ! ».
    static let minimumLetterCount = 40

    private let previousLetters: String
    /// Réponse à transformer, si c'est ce que demande la question.
    let textToTransform: String?

    /// `nil` quand une réponse identique serait légitime, ou qu'il n'y a pas de réponse précédente assez longue.
    init?(query: String, chatHistory: [ClassifierChatMessage]) {
        guard let previous = chatHistory.last(where: { $0.role == .assistant }) else { return nil }
        let letters = Self.letters(of: previous.content)
        guard letters.count >= Self.minimumLetterCount, !ConversationDeixis.asksToRepeat(query),
              letters != Self.letters(of: PromptTemplates.noRelevantInformationAnswer) else { return nil }
        let question = Self.letters(of: query)
        let isAskedAgain = chatHistory.contains { $0.role == .user && Self.letters(of: $0.content) == question }
        guard !isAskedAgain else { return nil }
        previousLetters = letters
        textToTransform = ConversationDeixis.asksToTransform(query) ? previous.content : nil
    }

    func isRepeat(_ answer: String) -> Bool {
        Self.letters(of: answer) == previousLetters
    }

    /// Vrai tant que `snapshot` peut encore devenir la réponse précédente.
    func mayBecomeRepeat(_ snapshot: String) -> Bool {
        previousLetters.hasPrefix(Self.letters(of: snapshot))
    }

    /// L'historique sans aucun exemplaire de la réponse recopiée.
    func historyWithoutRepeatedAnswer(_ history: [ClassifierChatMessage]) -> [ClassifierChatMessage] {
        history.filter { $0.role != .assistant || !isRepeat($0.content) }
    }

    /// Lettres seules : ni la ponctuation ni les numéros de source `[n]` ne font une réponse différente.
    private static func letters(of text: String) -> String {
        String(text.lowercased().filter(\.isLetter))
    }

    // MARK: - Génération

    func generate(prompt: String, retryPrompt: String, with provider: any AIGenerating) async throws -> String {
        let answer = try await provider.generate(prompt: prompt)
        guard isRepeat(answer) else { return answer }
        return try await secondAttempt(retryPrompt, with: provider) ?? answer
    }

    /// Même contrat que `streamGenerate(prompt:)` : chaque élément est le texte complet à cet instant.
    func stream(prompt: String, retryPrompt: String, with provider: any AIGenerating) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await forward(prompt: prompt, retryPrompt: retryPrompt, with: provider, to: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func forward(
        prompt: String, retryPrompt: String, with provider: any AIGenerating,
        to continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        var held: String?
        var isHolding = true
        do {
            for try await snapshot in await provider.streamGenerate(prompt: prompt) {
                if isHolding, mayBecomeRepeat(snapshot) {
                    held = snapshot
                } else {
                    isHolding = false
                    held = nil
                    continuation.yield(snapshot)
                }
            }
        } catch {
            if let held { continuation.yield(held) }
            throw error
        }
        guard let held else { return }
        try Task.checkCancellation()
        let retried = isRepeat(held) ? try await secondAttempt(retryPrompt, with: provider) : nil
        continuation.yield(retried ?? held)
    }

    /// `nil` si le second essai échoue ou ne rend rien : la première réponse vaut mieux qu'une erreur.
    private func secondAttempt(_ prompt: String, with provider: any AIGenerating) async throws -> String? {
        do {
            let text = try await provider.generate(prompt: prompt)
            return text.contains { !$0.isWhitespace } ? text : nil
        } catch {
            try Task.checkCancellation()
            return nil
        }
    }
}
