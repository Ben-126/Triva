//
//  ConversationTitleLanguage.swift
//  Triva
//
//  Created by ben podrojsky on 31/12/2026.
//

import Foundation
import NaturalLanguage

/// Langue du titre d'une conversation : celle de la question, sinon celle de l'app.
///
/// Constat : pour « Salut », Apple Intelligence écrivait « Greeting in French ». La consigne nomme donc la
/// langue, et le titre reçu est contrôlé. Pur : testé sans modèle.
nonisolated enum ConversationTitleLanguage {
    /// Mesuré : « Greeting » sort en anglais à 0,74, « Greeting in French » à 0,99 ; des noms propres comme
    /// « Star Wars » ou « Taylor Swift » restent sous 0,25.
    static let mismatchConfidence = 0.6
    /// Seules langues qui font refuser un titre : sur quelques mots, les autres sont trop souvent des erreurs
    /// (« Salutation » lu italien, « Menu » lu indonésien).
    private static let reliableLanguages: Set<NLLanguage> = [.french, .english, .spanish]

    /// Code de la langue attendue (« fr », « es »…), même règle que la réponse (`PromptTemplates`) ; question trop
    /// courte ou ambiguë : la langue de l'app.
    static func expectedCode(for question: String, interfaceLanguage: LegalLanguage) -> String {
        PromptTemplates.questionLanguageCode(for: question, interfaceLanguage: interfaceLanguage)
            ?? PromptTemplates.interfaceNLLanguage(interfaceLanguage).rawValue
    }

    /// Nom anglais de la langue, pour la consigne (elle-même en anglais).
    static func englishName(ofCode code: String) -> String {
        Locale(identifier: "en_US").localizedString(forIdentifier: code) ?? code
    }

    /// `false` seulement si le titre est nettement en français, en anglais ou en espagnol alors qu'une autre langue
    /// est attendue. Un titre fait uniquement de mots de la question (nom propre, terme étranger) est accepté.
    static func accepts(_ title: String, question: String, expectedCode: String) -> Bool {
        guard !words(of: title).isSubset(of: words(of: question)) else { return true }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(title)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first,
              reliableLanguages.contains(best.key), best.value >= mismatchConfidence else { return true }
        return best.key.rawValue == expectedCode
    }

    private static func words(of text: String) -> Set<String> {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return Set(folded.split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }
}
