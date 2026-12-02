//
//  SystemSpeechSynthesizer.swift
//  Triva
//
//  Chantier 2.7 (mission B) : le vrai synthétiseur vocal, `AVSpeechSynthesizer` (la synthèse se fait sur l'appareil,
//  rien n'est envoyé à un serveur). Voix du système, débit par défaut, réglages de VoiceOver repris s'il est actif.
//
//  Isolation : `AVSpeechSynthesizer` est `NS_SWIFT_NONSENDABLE`, donc créé et utilisé sur le main actor seulement. Ses
//  rappels arrivent sur une file quelconque : le délégué est `nonisolated` et repasse au main actor par un `Task`.
//  UN synthétiseur et UN délégué par lecture : le délégué connaît l'identifiant de SA lecture, donc aucun rappel
//  tardif d'une lecture arrêtée ne peut être pris pour celui de la suivante.
//
//  Session audio (iOS, iPadOS) : `usesApplicationAudioSession = false`. La dictée reconfigure la session de l'app ;
//  le synthétiseur a alors sa PROPRE session, qui mélange et baisse les autres sons et que le système active et
//  désactive lui-même. C'est ce qui évite que la lecture parte dans l'écouteur après une dictée. Pas de mode audio
//  d'arrière-plan : la pause à l'arrière-plan est décidée par la vue.
//

import AVFoundation
import Foundation
import Synchronization
import os

final class SystemSpeechSynthesizer: SpeechSynthesizing {
    var onEvent: ((SpeechSynthesisEvent) -> Void)?

    private let appLanguage: String
    private var active: (synthesizer: AVSpeechSynthesizer, delegate: SpeechPlaybackDelegate)?

    init(appLanguage: String = Bundle.main.preferredLocalizations.first ?? SpeechVoiceResolver.lastResortLanguage) {
        self.appLanguage = appLanguage
    }

    func speak(_ request: SpeechRequest) {
        stop()
        let synthesizer = AVSpeechSynthesizer()
        #if os(iOS)
        synthesizer.usesApplicationAudioSession = false
        #endif
        let delegate = SpeechPlaybackDelegate(playbackID: request.playbackID, utteranceCount: request.utterances.count) { [weak self] event in
            Task { @MainActor in self?.deliver(event) }
        }
        synthesizer.delegate = delegate
        active = (synthesizer, delegate)

        let voice = SpeechVoiceResolver.voice(forLanguage: request.languageCode, appLanguage: appLanguage)
        Self.logChosenVoice(voice)
        for text in request.utterances {
            synthesizer.speak(makeUtterance(text, voice: voice))
        }
    }

    func pause() -> Bool {
        active?.synthesizer.pauseSpeaking(at: .word) ?? false
    }

    func resume() -> Bool {
        active?.synthesizer.continueSpeaking() ?? false
    }

    func stop() {
        guard let active else { return }
        self.active = nil
        _ = active.synthesizer.stopSpeaking(at: .immediate)
    }

    /// Journal (mission MV) : la voix choisie, jamais le texte lu. `prefersAssistiveTechnologySettings` peut la remplacer
    /// par celle de VoiceOver quand il est actif.
    private static func logChosenVoice(_ voice: AVSpeechSynthesisVoice?) {
        guard let voice else {
            VoiceLog.logger.notice("Lecture : aucune voix trouvée, voix par défaut du système")
            return
        }
        VoiceLog.logger.notice(
            "Lecture : voix \(voice.identifier, privacy: .public), langue \(voice.language, privacy: .public), qualité \(voice.quality.rawValue, privacy: .public)"
        )
    }

    private func makeUtterance(_ text: String, voice: AVSpeechSynthesisVoice?) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.prefersAssistiveTechnologySettings = true
        return utterance
    }

    /// Sur le main actor : libère la lecture finie, puis prévient le centre.
    private func deliver(_ event: SpeechSynthesisEvent) {
        let id: UUID
        switch event {
        case .finished(let finishedID), .cancelled(let finishedID): id = finishedID
        }
        if active?.delegate.playbackID == id { active = nil }
        onEvent?(event)
    }
}

/// Délégué d'UNE lecture. `nonisolated` et `Sendable` : appelé sur n'importe quelle file, il ne garde que des
/// valeurs immuables et un compteur protégé, puis transmet un événement `Sendable`.
nonisolated final class SpeechPlaybackDelegate: NSObject, AVSpeechSynthesizerDelegate, Sendable {
    let playbackID: UUID
    private let utteranceCount: Int
    private let report: @Sendable (SpeechSynthesisEvent) -> Void
    private let finishedCount = Mutex(0)

    init(playbackID: UUID, utteranceCount: Int, report: @escaping @Sendable (SpeechSynthesisEvent) -> Void) {
        self.playbackID = playbackID
        self.utteranceCount = utteranceCount
        self.report = report
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let done = finishedCount.withLock { count -> Int in
            count += 1
            return count
        }
        if done >= utteranceCount { report(.finished(playbackID)) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        report(.cancelled(playbackID))
    }
}
