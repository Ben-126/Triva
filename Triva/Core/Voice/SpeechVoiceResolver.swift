//
//  SpeechVoiceResolver.swift
//  Triva
//
//  Chantier 2.7 (mission B) : dans quelle langue et avec quelle voix une réponse est lue. Aucune voix n'est choisie
//  dans Triva : on prend celle du système (`AVSpeechSynthesisVoice(language:)` renvoie la voix de meilleure qualité
//  installée). La langue vient du texte lui-même (NaturalLanguage) ; texte trop court ou détection peu sûre :
//  langue de l'appareil. Logique pure, détection et recherche de voix injectables pour les tests.
//

import AVFoundation
import Foundation
import NaturalLanguage

nonisolated enum SpeechVoiceResolver {
    /// En dessous, la détection n'est pas fiable (un « Oui. » est dans toutes les langues).
    static let minimumTextLength = 20
    /// Probabilité minimale de la meilleure hypothèse de `NLLanguageRecognizer`.
    static let minimumConfidence = 0.6
    /// Quand l'appareil ne donne aucune langue (ne devrait pas arriver).
    static let lastResortLanguage = "fr"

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

    /// `AVSpeechSynthesisVoice(language:)` ; pour un code sans région (`en`), que le système peut refuser, la voix
    /// installée de cette langue ayant la meilleure qualité.
    static func systemVoice(for language: String) -> AVSpeechSynthesisVoice? {
        if let voice = AVSpeechSynthesisVoice(language: language) { return voice }
        let base = baseLanguage(of: language)
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { baseLanguage(of: $0.language) == base }
            .max { $0.quality.rawValue < $1.quality.rawValue }
    }

    // MARK: - Aides

    private static func normalized(_ language: String) -> String {
        let cleaned = language.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-")
        return cleaned.isEmpty ? lastResortLanguage : cleaned
    }

    private static func baseLanguage(of code: String) -> String {
        let separators: Set<Character> = ["-", "_"]
        return String(code.prefix { !separators.contains($0) }).lowercased()
    }
}
