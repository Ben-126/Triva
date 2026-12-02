//
//  SpeechPlaybackCenter.swift
//  Triva
//
//  Chantier 2.7 (mission B) : le centre de lecture à voix haute. UNE seule lecture dans toute l'app (toutes fenêtres
//  confondues) : lancer une autre réponse arrête la première. Les boutons « Écouter » lisent `current` ; les règles
//  d'arrêt (message disparu, « Tout effacer », micro qui s'ouvre, app en arrière-plan) appellent `stop` / `pause`.
//  L'état est décidé ICI, à partir de ce que répond le synthétiseur à chaque ordre ; son rappel ne sert qu'à la fin
//  naturelle ou à une coupure du système, et un identifiant de lecture écarte les rappels d'une lecture périmée.
//

import Foundation
import Observation

@Observable
final class SpeechPlaybackCenter {
    enum PlaybackState: Sendable, Equatable {
        case speaking
        case paused
    }

    struct PlaybackItem: Equatable {
        let answerID: UUID
        var state: PlaybackState
    }

    /// La lecture partagée par toute l'app. Créée à la première utilisation seulement (les tests ne la touchent pas).
    static let shared = SpeechPlaybackCenter(synthesizer: SystemSpeechSynthesizer())

    /// La réponse lue ou en pause ; `nil` quand rien n'est lu.
    private(set) var current: PlaybackItem?

    @ObservationIgnored private let synthesizer: any SpeechSynthesizing
    @ObservationIgnored private let languageResolver: (String) -> String
    @ObservationIgnored private let makePlaybackID: () -> UUID
    @ObservationIgnored private var currentPlaybackID: UUID?

    /// - Parameter languageResolver: texte lu -> code de langue. Par défaut : détection du texte, langue de
    ///   l'appareil en repli (`SpeechVoiceResolver`).
    init(
        synthesizer: any SpeechSynthesizing,
        languageResolver: @escaping (String) -> String = SpeechPlaybackCenter.defaultLanguage(forText:),
        makePlaybackID: @escaping () -> UUID = UUID.init
    ) {
        self.synthesizer = synthesizer
        self.languageResolver = languageResolver
        self.makePlaybackID = makePlaybackID
        synthesizer.onEvent = { [weak self] event in self?.handle(event) }
    }

    nonisolated static func defaultLanguage(forText text: String) -> String {
        SpeechVoiceResolver.languageCode(forText: text, deviceLanguage: Locale.preferredLanguages.first ?? "")
    }

    // MARK: - Lecture

    /// L'état de la lecture de cette réponse, ou `nil` si ce n'est pas elle qui est lue.
    func state(for answerID: UUID) -> PlaybackState? {
        current?.answerID == answerID ? current?.state : nil
    }

    /// Lit une réponse (TL;DR puis corps, voir `SpokenAnswerText`). `false` si elle n'a rien à lire.
    ///
    /// La langue est détectée sur le texte de la réponse SANS les mots que la voix dit à la place d'un bloc de code
    /// ou d'une adresse (ils sont dans la langue de l'interface, et fausseraient la détection) ; ces mots sont
    /// ensuite demandés dans la langue détectée, celle de la voix.
    @discardableResult
    func play(answerID: UUID, tldr: String?, body: String) -> Bool {
        let languageCode = languageResolver(SpokenAnswerText.languageSample(tldr: tldr, body: body))
        let utterances = SpokenAnswerText.utterances(tldr: tldr, body: body, language: languageCode)
        return play(answerID: answerID, utterances: utterances, languageCode: languageCode)
    }

    /// Lit ces énoncés et remplace toute lecture en cours. `false`, sans toucher à la lecture en cours, s'il
    /// n'y a rien à lire.
    @discardableResult
    func play(answerID: UUID, utterances: [String]) -> Bool {
        play(answerID: answerID, utterances: utterances, languageCode: nil)
    }

    /// `languageCode` : déjà détecté par l'appelant ; `nil` : détecté ici sur les énoncés.
    private func play(answerID: UUID, utterances: [String], languageCode: String?) -> Bool {
        let spoken = utterances.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !spoken.isEmpty else { return false }
        if current != nil { synthesizer.stop() }
        let playbackID = makePlaybackID()
        currentPlaybackID = playbackID
        current = PlaybackItem(answerID: answerID, state: .speaking)
        let language = languageCode ?? languageResolver(spoken.joined(separator: "\n\n"))
        synthesizer.speak(SpeechRequest(playbackID: playbackID, utterances: spoken, languageCode: language))
        return true
    }

    /// Met la lecture en pause. `true` seulement si elle était en cours et que le synthétiseur a obéi.
    @discardableResult
    func pause() -> Bool {
        guard current?.state == .speaking, synthesizer.pause() else { return false }
        current?.state = .paused
        return true
    }

    /// Reprend une lecture en pause. `true` seulement si elle était en pause et que le synthétiseur a obéi.
    @discardableResult
    func resume() -> Bool {
        guard current?.state == .paused, synthesizer.resume() else { return false }
        current?.state = .speaking
        return true
    }

    /// Le bouton « Mettre en pause » / « Reprendre » d'une réponse. Sans effet si c'est une autre réponse qui est lue.
    func togglePause(answerID: UUID) {
        guard let current, current.answerID == answerID else { return }
        switch current.state {
        case .speaking: pause()
        case .paused: resume()
        }
    }

    /// Arrête la lecture, quelle qu'elle soit. Sans effet quand rien n'est lu.
    func stop() {
        guard current != nil else { return }
        synthesizer.stop()
        clear()
    }

    /// Arrête la lecture seulement si c'est celle de cette réponse (message disparu, conversation changée).
    func stop(answerID: UUID) {
        guard current?.answerID == answerID else { return }
        stop()
    }

    // MARK: - Rappels du synthétiseur

    private func handle(_ event: SpeechSynthesisEvent) {
        switch event {
        case .finished(let id), .cancelled(let id):
            guard id == currentPlaybackID else { return }
            clear()
        }
    }

    private func clear() {
        current = nil
        currentPlaybackID = nil
    }
}
