//
//  SpeechVoiceResolverTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : la langue dans laquelle une réponse est lue. Détection par NaturalLanguage, repli sur
//  la langue de l'appareil quand le texte est trop court ou la détection peu sûre. Logique pure.
//

import AVFoundation
import Foundation
import Testing
@testable import Triva

@Suite("Langue de lecture")
struct SpeechVoiceResolverTests {
    // MARK: - Détection réelle (NaturalLanguage)

    @Test("La langue d'une vraie phrase est reconnue", arguments: [
        ("Paris est la capitale de la France et la plus grande ville du pays.", "fr"),
        ("The capital of France is Paris, which is also the largest city in the country.", "en"),
        ("Madrid es la capital de España y la ciudad más grande del país.", "es")
    ])
    func detectsRealLanguages(text: String, expected: String) {
        #expect(SpeechVoiceResolver.detectedLanguage(in: text)?.code == expected)
    }

    @Test("Réponse en anglais sur un appareil en français : lue en anglais")
    func englishAnswerOnFrenchDevice() {
        let text = "The capital of France is Paris, which is also the largest city in the country."
        #expect(SpeechVoiceResolver.languageCode(forText: text, deviceLanguage: "fr-FR") == "en")
    }

    @Test("Réponse en espagnol sur un appareil en anglais : lue en espagnol")
    func spanishAnswerOnEnglishDevice() {
        let text = "Madrid es la capital de España y la ciudad más grande del país."
        #expect(SpeechVoiceResolver.languageCode(forText: text, deviceLanguage: "en-US") == "es")
    }

    // MARK: - Règles de choix (détection injectée)

    private typealias Detection = (code: String, confidence: Double)
    private let longText = "Un texte assez long pour que la détection soit tentée sans hésitation."

    @Test("Texte trop court : langue de l'appareil, sans même tenter la détection")
    func shortTextUsesDeviceLanguage() {
        var detectorCalled = false
        let code = SpeechVoiceResolver.languageCode(forText: "Oui.", deviceLanguage: "fr-FR") { _ in
            detectorCalled = true
            return ("en", 0.99)
        }
        #expect(code == "fr-FR")
        #expect(!detectorCalled)
    }

    @Test("Texte fait de blancs : langue de l'appareil")
    func blankTextUsesDeviceLanguage() {
        #expect(SpeechVoiceResolver.languageCode(forText: "      \n      \n      ", deviceLanguage: "es-ES") == "es-ES")
    }

    @Test("Aucune langue détectée : langue de l'appareil")
    func noDetectionUsesDeviceLanguage() {
        let code = SpeechVoiceResolver.languageCode(forText: longText, deviceLanguage: "fr-FR") { _ in nil }
        #expect(code == "fr-FR")
    }

    @Test("Détection peu sûre : langue de l'appareil")
    func lowConfidenceUsesDeviceLanguage() {
        let code = SpeechVoiceResolver.languageCode(forText: longText, deviceLanguage: "fr-FR") { _ in ("en", 0.4) }
        #expect(code == "fr-FR")
    }

    @Test("Détection sûre d'une autre langue : cette langue")
    func confidentOtherLanguageWins() {
        let code = SpeechVoiceResolver.languageCode(forText: longText, deviceLanguage: "fr-FR") { _ in ("de", 0.95) }
        #expect(code == "de")
    }

    @Test("Même langue que l'appareil : l'identifiant complet de l'appareil est gardé (région comprise)")
    func sameLanguageKeepsDeviceRegion() {
        let code = SpeechVoiceResolver.languageCode(forText: longText, deviceLanguage: "fr-CA") { _ in ("fr", 0.9) }
        #expect(code == "fr-CA")
    }

    @Test("Un identifiant d'appareil avec souligné est ramené au format BCP-47")
    func underscoreDeviceLanguageIsNormalised() {
        let code = SpeechVoiceResolver.languageCode(forText: "Oui.", deviceLanguage: "fr_CA")
        #expect(code == "fr-CA")
    }

    @Test("Appareil sans langue connue : français par défaut")
    func emptyDeviceLanguageFallsBackToFrench() {
        #expect(SpeechVoiceResolver.languageCode(forText: "Oui.", deviceLanguage: "") == "fr")
    }

    @Test("Seuils : 20 caractères de texte, 0,6 de confiance")
    func thresholds() {
        let atLimit = String(repeating: "a", count: SpeechVoiceResolver.minimumTextLength)
        let belowLimit = String(repeating: "a", count: SpeechVoiceResolver.minimumTextLength - 1)
        #expect(SpeechVoiceResolver.languageCode(forText: atLimit, deviceLanguage: "fr") { _ in ("en", 0.6) } == "en")
        #expect(SpeechVoiceResolver.languageCode(forText: belowLimit, deviceLanguage: "fr") { _ in ("en", 0.9) } == "fr")
        #expect(SpeechVoiceResolver.languageCode(forText: atLimit, deviceLanguage: "fr") { _ in ("en", 0.59) } == "fr")
    }

    // MARK: - Voix

    @Test("Voix : la langue demandée d'abord, puis celle de l'app, puis la voix par défaut du système")
    func voiceLookupOrder() {
        var asked: [String] = []
        let none = SpeechVoiceResolver.voice(forLanguage: "xx-YY", appLanguage: "fr") { code in
            asked.append(code)
            return nil
        }
        #expect(none == nil)
        #expect(asked == ["xx-YY", "fr"])
    }

    @Test("Voix : la langue demandée suffit, la langue de l'app n'est pas cherchée")
    func voiceLookupStopsAtFirstMatch() throws {
        let stand = try #require(AVSpeechSynthesisVoice.speechVoices().first, "aucune voix sur cette machine")
        var asked: [String] = []
        let voice = SpeechVoiceResolver.voice(forLanguage: "en-US", appLanguage: "fr") { code in
            asked.append(code)
            return stand
        }
        #expect(voice?.identifier == stand.identifier)
        #expect(asked == ["en-US"])
    }
}
