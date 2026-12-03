//
//  FeedLanguageGuard.swift
//  Triva
//
//  Created by ben podrojsky on 03/12/2026.
//

import Foundation
import NaturalLanguage

/// Écarte d'un flux les articles écrits dans une autre langue que celle qu'annonce sa source
/// (`FeedSource.expectedLanguage`).
///
/// Cas réel (relevé du 2026-12-03) : The Conversation España republie de temps en temps un
/// article resté en anglais, 6 sur 75 dans ses trois flux, jusqu'à 4 sur 25 pour l'économie.
/// Un lecteur en espagnol n'a pas à trouver « Voting rights for AI? » dans Arte y cultura.
///
/// ## Principe : dans le doute, l'article reste
/// Un article n'est écarté que si le système (`NLLanguageRecognizer`) est sûr
/// (`rejectionConfidence`) qu'il est dans une AUTRE langue de l'app (`DiscoverLanguage`). Un texte
/// trop court, une langue hors de l'app (catalan, portugais : les langues proches de l'espagnol,
/// où la détection se trompe le plus) ou une détection impossible laissent passer l'article.
/// Les sources sans langue annoncée ne sont jamais filtrées.
nonisolated enum FeedLanguageGuard {
    /// En dessous, la détection n'est pas fiable (un titre de deux mots est dans toutes les langues).
    static let minimumTextLength = 30
    /// Probabilité minimale de la meilleure hypothèse pour écarter un article.
    static let rejectionConfidence = 0.7
    /// Part de l'extrait analysée : assez pour trancher, sans lire un résumé entier.
    static let maximumSummaryLength = 240

    /// Langue détectée (code BCP-47 court, « es ») et confiance du système.
    typealias Detection = (code: String, confidence: Double)

    /// Vrai si l'article peut être affiché pour une source qui écrit en `expected`.
    static func accepts(
        _ item: FeedItem,
        expected: DiscoverLanguage?,
        detect: (String) -> Detection? = { detectedLanguage(in: $0) }
    ) -> Bool {
        guard let expected else { return true }
        let text = analysedText(of: item)
        guard text.count >= minimumTextLength,
              let detection = detect(text),
              detection.confidence >= rejectionConfidence,
              detection.code != expected.rawValue,
              DiscoverLanguage(rawValue: detection.code) != nil
        else { return true }
        return false
    }

    /// Le titre, suivi du début de l'extrait quand il y en a un.
    static func analysedText(of item: FeedItem) -> String {
        guard let summary = item.summary?.trimmingCharacters(in: .whitespacesAndNewlines),
              !summary.isEmpty else { return item.title }
        return "\(item.title). \(summary.prefix(maximumSummaryLength))"
    }

    /// La meilleure hypothèse de `NLLanguageRecognizer`, ou `nil`.
    static func detectedLanguage(in text: String) -> Detection? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first else { return nil }
        return (best.key.rawValue, best.value)
    }
}
