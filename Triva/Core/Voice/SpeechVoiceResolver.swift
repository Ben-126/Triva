//
//  SpeechVoiceResolver.swift
//  Triva
//
//  Chantier 2.7 (mission B) : dans quelle langue et avec quelle voix une réponse est lue. La langue vient du texte
//  lui-même (NaturalLanguage) ; texte trop court ou détection peu sûre : langue de l'appareil.
//
//  Mission MV (essai de Ben du 02/12, décision de Ben : la plus belle voix, choisie toute seule, sans réglage) :
//  `AVSpeechSynthesisVoice(language:)` peut rendre la voix « compacte » même quand une voix améliorée ou premium est
//  installée. Les voix Siri ne sont PAS proposées aux apps (vérifié dans le bac à sable de Triva sur le Mac : absentes de
//  `speechVoices()`, `init(identifier:)` rend `nil`) ; seules les voix téléchargées dans « Contenu énoncé » comptent.
//  On part du choix du système et on ne le remplace QUE par une voix de qualité strictement supérieure, de la même
//  langue, jamais « fantaisie » ni personnelle. La région demandée (ou celle du choix du système) passe avant la qualité.
//  Le choix d'une voix dans Réglages > Accessibilité > Contenu énoncé n'est exposé par aucune API publique ; quand
//  VoiceOver est actif, `prefersAssistiveTechnologySettings` lui laisse sa voix. Logique pure, testée.
//

import AVFoundation
import Foundation
import NaturalLanguage

/// Une voix installée, réduite à ce qui compte pour le choix (testable sans le vrai système).
nonisolated struct SpeechVoiceCandidate: Equatable, Sendable {
    let identifier: String
    let language: String
    /// `AVSpeechSynthesisVoiceQuality.rawValue` : 1 par défaut, 2 améliorée, 3 premium.
    let quality: Int
    let isNovelty: Bool
    let isPersonal: Bool

    init(identifier: String, language: String, quality: Int, isNovelty: Bool, isPersonal: Bool) {
        self.identifier = identifier
        self.language = language
        self.quality = quality
        self.isNovelty = isNovelty
        self.isPersonal = isPersonal
    }

    init(_ voice: AVSpeechSynthesisVoice) {
        self.init(
            identifier: voice.identifier,
            language: voice.language,
            quality: voice.quality.rawValue,
            isNovelty: voice.voiceTraits.contains(.isNoveltyVoice),
            isPersonal: voice.voiceTraits.contains(.isPersonalVoice)
        )
    }
}

nonisolated enum SpeechVoiceResolver {
    /// En dessous, la détection n'est pas fiable (un « Oui. » est dans toutes les langues).
    static let minimumTextLength = 20
    /// Probabilité minimale de la meilleure hypothèse de `NLLanguageRecognizer`.
    static let minimumConfidence = 0.6
    /// Quand l'appareil ne donne aucune langue (ne devrait pas arriver) : l'anglais, comme le système pour une
    /// langue que Triva ne gère pas (`developmentRegion` = en ; W29).
    static let lastResortLanguage = "en"

    typealias Detection = (code: String, confidence: Double)

    // MARK: - Langue

    /// La langue du texte et la confiance du système, ou `nil`.
    static func detectedLanguage(in text: String) -> Detection? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first else { return nil }
        return (best.key.rawValue, best.value)
    }

    /// Le code de langue (BCP-47) dans lequel lire `text`. Si la langue détectée est celle de l'appareil, on garde
    /// l'identifiant complet de l'appareil (`fr-CA` plutôt que `fr`) pour que la région choisie par Ben reste.
    static func languageCode(
        forText text: String,
        deviceLanguage: String,
        detect: (String) -> Detection? = { detectedLanguage(in: $0) }
    ) -> String {
        let device = normalized(deviceLanguage)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minimumTextLength,
              let detection = detect(trimmed),
              detection.confidence >= minimumConfidence else { return device }
        return baseLanguage(of: detection.code) == baseLanguage(of: device) ? device : detection.code
    }

    // MARK: - Voix

    /// La voix pour `language`, sinon celle de la langue de l'app ; `nil` laisse le système prendre sa voix par défaut.
    static func voice(
        forLanguage language: String,
        appLanguage: String,
        lookup: (String) -> AVSpeechSynthesisVoice? = { systemVoice(for: $0) }
    ) -> AVSpeechSynthesisVoice? {
        lookup(language) ?? lookup(appLanguage)
    }

    /// La plus belle voix installée pour `language` (voir l'en-tête), ou `nil` si aucune voix de cette langue.
    static func systemVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let installed = AVSpeechSynthesisVoice.speechVoices()
        let systemPick = AVSpeechSynthesisVoice(language: language) ?? regionalSystemPick(for: language, among: installed)
        guard let identifier = bestVoiceIdentifier(
            forLanguage: language,
            systemPick: systemPick.map(SpeechVoiceCandidate.init),
            installed: installed.map(SpeechVoiceCandidate.init)
        ) else { return nil }
        return installed.first { $0.identifier == identifier } ?? systemPick
    }

    /// Code sans région refusé par le système (`en`) : la voix du système pour la première région installée de cette langue,
    /// pour que les égalités restent au choix d'Apple et jamais à une voix comme Grandma.
    private static func regionalSystemPick(for language: String, among installed: [AVSpeechSynthesisVoice]) -> AVSpeechSynthesisVoice? {
        let base = baseLanguage(of: language)
        let regional = Set(installed.map(\.language).filter { baseLanguage(of: $0) == base }).sorted()
        return regional.lazy.compactMap { AVSpeechSynthesisVoice(language: $0) }.first
    }

    /// Règle pure. `systemPick` : la voix que le système donne pour `language` (gagne toutes les égalités).
    static func bestVoiceIdentifier(
        forLanguage language: String,
        systemPick: SpeechVoiceCandidate?,
        installed: [SpeechVoiceCandidate]
    ) -> String? {
        let base = baseLanguage(of: language)
        let pick = systemPick.flatMap { baseLanguage(of: $0.language) == base ? $0 : nil }
        let preferredRegion = region(of: language) ?? pick.flatMap { region(of: $0.language) }
        let floor = pick?.quality ?? 0
        let better = installed.filter {
            !$0.isNovelty && !$0.isPersonal && baseLanguage(of: $0.language) == base && $0.quality > floor
        }
        let ranked = better.sorted { lhs, rhs in
            let lhsLocal = region(of: lhs.language) == preferredRegion
            let rhsLocal = region(of: rhs.language) == preferredRegion
            if lhsLocal != rhsLocal { return lhsLocal }
            if lhs.quality != rhs.quality { return lhs.quality > rhs.quality }
            return lhs.identifier < rhs.identifier
        }
        return ranked.first?.identifier ?? pick?.identifier
    }

    // MARK: - Aides

    private static func normalized(_ language: String) -> String {
        let cleaned = language.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-")
        return cleaned.isEmpty ? lastResortLanguage : cleaned
    }

    private static let codeSeparators: Set<Character> = ["-", "_"]

    private static func baseLanguage(of code: String) -> String {
        String(code.prefix { !codeSeparators.contains($0) }).lowercased()
    }

    /// La région d'un code (`fr-CA` → `ca`, `fr_fr` → `fr`), ou `nil` pour un code sans région.
    private static func region(of code: String) -> String? {
        let parts = code.split(whereSeparator: { codeSeparators.contains($0) })
        return parts.count > 1 ? parts.last.map { $0.lowercased() } : nil
    }
}
