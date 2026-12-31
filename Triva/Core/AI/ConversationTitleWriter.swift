//
//  ConversationTitleWriter.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation

/// Écrit le titre d'une conversation à partir de sa première question (mission T1, demande de
/// Ben du 09/12/2026). Derrière un protocole : `ChatViewModel` et les tests ne connaissent pas
/// les moteurs.
///
/// Contrat : `nil` quand rien n'a marché (erreur, délai dépassé, sortie vide, absurde ou dans une autre langue) ; le
/// titre provisoire (début de la question) reste alors en place. Ne lève jamais.
nonisolated protocol ConversationTitleGenerating: Sendable {
    func generateTitle(for question: String) async -> String?
}

/// Nettoyage d'un titre écrit par une IA. Pur : testé sans modèle.
nonisolated enum ConversationTitleCleaner {
    /// Au-delà, la sortie n'est pas un titre (le modèle a répondu à la question) : repli.
    static let maxRawLineLength = 160
    /// Une ligne sans au moins ce nombre de lettres ou chiffres n'est pas un titre.
    static let minimumSignificantCharacters = 2

    private static let wrappingCharacters = CharacterSet(charactersIn: "\"'«»“”„‘’`*#_ ")
    private static let trailingPunctuation = CharacterSet(charactersIn: ".。…")
    private static let introductionEndings: Set<Character> = [":", "："]
    private static let labelPrefixes = ["titre", "title", "título", "titulo"]

    /// Une ligne, sans guillemets ni point final, au plus `ConversationTitleBuilder.maxTitleLength`
    /// caractères. `nil` si la sortie est vide ou absurde.
    static func clean(_ raw: String) -> String? {
        guard let line = titleLine(in: raw) else { return nil }
        guard line.count <= maxRawLineLength else { return nil }

        var text = strippingLabel(from: line)
        text = text.trimmingCharacters(in: wrappingCharacters)
        text = text.trimmingCharacters(in: trailingPunctuation)
        text = text.trimmingCharacters(in: wrappingCharacters)
        text = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")

        let significant = text.filter { $0.isLetter || $0.isNumber }.count
        guard significant >= minimumSignificantCharacters else { return nil }
        guard text != ConversationTitleBuilder.fallbackTitle else { return nil }
        return ConversationTitleBuilder.title(from: text, maxLength: ConversationTitleBuilder.maxTitleLength)
    }

    /// Première ligne non vide ; si elle n'est qu'une introduction (« Voici un titre : »), la ligne suivante.
    private static func titleLine(in raw: String) -> String? {
        let lines = raw.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }
        guard let last = first.last, introductionEndings.contains(last) else { return first }
        return lines.dropFirst().first
    }

    /// « Titre : Nombre d'habitants » -> « Nombre d'habitants » (le modèle recopie parfois le mot de la consigne).
    private static func strippingLabel(from line: String) -> String {
        let stripped = line.trimmingCharacters(in: wrappingCharacters)
        guard let colon = stripped.firstIndex(of: ":") else { return stripped }
        let label = stripped[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        guard labelPrefixes.contains(label) else { return stripped }
        return String(stripped[stripped.index(after: colon)...])
    }
}

/// Ordre de repli décidé par Ben :
/// 1. Apple Intelligence (modèle par défaut de Triva, via le routage existant) quand il est disponible ;
/// 2. sinon le moteur choisi par l'utilisateur (MLX, ou cloud dont l'accord est déjà donné) ;
/// 3. sinon (ou en cas d'erreur, de délai, de sortie vide) `nil` : le titre provisoire reste.
///
/// UN SEUL essai, sur UN SEUL moteur : si Apple Intelligence est disponible mais échoue, on ne
/// bascule PAS vers le moteur choisi (la question ne part pas chez un fournisseur cloud parce
/// qu'un modèle local a eu un raté).
nonisolated struct ConversationTitleWriter: ConversationTitleGenerating {
    /// Délai maximal de TOUT l'essai (résolution du moteur comprise).
    static let defaultTimeout: Duration = .seconds(20)
    /// Taille maximale de la question envoyée au modèle : un titre n'a pas besoin de plus.
    static let maxQuestionCharacters = 500

    let appleProvider: @Sendable () async -> (any AIGenerating)?
    let chosenProvider: @Sendable () async -> (any AIGenerating)?
    let timeout: Duration
    /// Langue de l'app, pour une question trop courte ou ambiguë.
    let interfaceLanguage: LegalLanguage

    init(
        appleProvider: @escaping @Sendable () async -> (any AIGenerating)?,
        chosenProvider: @escaping @Sendable () async -> (any AIGenerating)?,
        timeout: Duration = ConversationTitleWriter.defaultTimeout,
        interfaceLanguage: LegalLanguage = .current
    ) {
        self.appleProvider = appleProvider
        self.chosenProvider = chosenProvider
        self.timeout = timeout
        self.interfaceLanguage = interfaceLanguage
    }

    func generateTitle(for question: String) async -> String? {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let languageCode = ConversationTitleLanguage.expectedCode(for: trimmed, interfaceLanguage: interfaceLanguage)
        let prompt = Self.prompt(for: trimmed, languageCode: languageCode)
        let appleProvider = appleProvider
        let chosenProvider = chosenProvider
        let timeout = timeout

        // Délai STRICT : le travail et le minuteur sont des tâches libres, la première qui finit répond et
        // l'autre est annulée ; un moteur qui ignore l'annulation ne retarde donc jamais le retour.
        let gate = TitleResultGate()
        let work = Task.detached(priority: .utility) {
            let provider: (any AIGenerating)?
            if let apple = await appleProvider() {
                provider = apple
            } else {
                provider = await chosenProvider()
            }
            guard let provider, !Task.isCancelled,
                  let raw = try? await provider.generate(prompt: prompt) else {
                gate.finish(nil)
                return
            }
            guard !Task.isCancelled, let title = ConversationTitleCleaner.clean(raw),
                  ConversationTitleLanguage.accepts(title, question: trimmed, expectedCode: languageCode) else {
                gate.finish(nil)
                return
            }
            gate.finish(title)
        }
        let timer = Task.detached(priority: .utility) {
            try? await Task.sleep(for: timeout)
            gate.finish(nil)
        }
        return await withTaskCancellationHandler {
            let title = await gate.value()
            work.cancel()
            timer.cancel()
            return title
        } onCancel: {
            gate.finish(nil)
            work.cancel()
            timer.cancel()
        }
    }

    /// Consigne en anglais (les petits modèles la suivent mieux) ; la langue du titre y est nommée, sinon une
    /// question courte (« Salut ») recevait un titre en anglais.
    static func prompt(for question: String, languageCode: String) -> String {
        let shortened = String(question.prefix(maxQuestionCharacters))
        return """
        Write a short title (3 to 8 words) that says what the following question is about, \
        in the same language as the question. Answer with the title only: one line, \
        no quotation marks, no final period. Do not answer the question. \
        The title must be written in \(ConversationTitleLanguage.englishName(ofCode: languageCode)).

        Question: \(shortened)
        """
    }
}

/// Porte à premier résultat : `finish` n'a d'effet qu'une fois, `value()` rend ce premier résultat (même si
/// `finish` a eu lieu avant l'attente).
nonisolated final class TitleResultGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isDone = false
    private var result: String?
    private var waiter: CheckedContinuation<String?, Never>?

    func finish(_ title: String?) {
        lock.lock()
        guard !isDone else { lock.unlock(); return }
        isDone = true
        result = title
        let pending = waiter
        waiter = nil
        lock.unlock()
        pending?.resume(returning: title)
    }

    func value() async -> String? {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isDone {
                let ready = result
                lock.unlock()
                continuation.resume(returning: ready)
            } else {
                waiter = continuation
                lock.unlock()
            }
        }
    }
}
