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

    @Test("Appareil sans langue connue : anglais par défaut (comme le système, developmentRegion en)")
    func emptyDeviceLanguageFallsBackToEnglish() {
        #expect(SpeechVoiceResolver.lastResortLanguage == "en")
        #expect(SpeechVoiceResolver.languageCode(forText: "Oui.", deviceLanguage: "") == "en")
        #expect(SpeechVoiceResolver.languageCode(forText: "Oui.", deviceLanguage: "   ") == "en")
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

// MARK: - Mission MV (essai de Ben du 02/12) : la plus belle voix installée, choisie toute seule

/// `AVSpeechSynthesisVoice(language: "fr-FR")` peut rendre Thomas « compact » alors qu'une voix de qualité supérieure est
/// installée. Les voix Eloquence (Grandma, Rocko…) ont la même qualité que Thomas et ne sont pas marquées « fantaisie » :
/// elles ne doivent jamais gagner une égalité. Les identifiants ci-dessous sont fictifs.
@Suite("Choix de la plus belle voix")
struct SpeechVoiceQualityChoiceTests {
    private typealias Candidate = SpeechVoiceCandidate

    private static func voice(
        _ identifier: String, _ language: String, _ quality: Int, novelty: Bool = false, personal: Bool = false
    ) -> Candidate {
        Candidate(identifier: identifier, language: language, quality: quality, isNovelty: novelty, isPersonal: personal)
    }

    private let thomas = voice("compact.fr-FR.Thomas", "fr-FR", 1)
    private let grandma = voice("eloquence.fr-FR.Grandma", "fr-FR", 1)
    private let siriFR = voice("siri.natural.fr-FR-D", "fr-FR", 2)
    private let premiumFR = voice("premium.fr-FR.Audrey", "fr-FR", 3)
    private let premiumCA = voice("premium.fr-CA.Amelie", "fr-CA", 3)
    private let enhancedCA = voice("enhanced.fr-CA.Amelie", "fr-CA", 2)

    private func best(_ language: String, pick: Candidate?, _ installed: [Candidate]) -> String? {
        SpeechVoiceResolver.bestVoiceIdentifier(forLanguage: language, systemPick: pick, installed: installed)
    }

    @Test("Une voix améliorée (Siri) installée remplace la voix compacte choisie par le système")
    func enhancedBeatsCompact() {
        #expect(best("fr-FR", pick: thomas, [thomas, grandma, siriFR]) == siriFR.identifier)
    }

    @Test("Premium passe avant améliorée, améliorée avant par défaut")
    func premiumBeatsEnhanced() {
        #expect(best("fr-FR", pick: thomas, [thomas, siriFR, premiumFR]) == premiumFR.identifier)
    }

    @Test("Que des voix de base : on garde celle du système, jamais Grandma ni une autre à égalité")
    func defaultOnlyKeepsSystemPick() {
        #expect(best("fr-FR", pick: thomas, [grandma, thomas]) == thomas.identifier)
        #expect(best("fr-FR", pick: thomas, [thomas, grandma]) == thomas.identifier)
    }

    @Test("La voix du système déjà la meilleure : elle reste (le choix d'Apple gagne les égalités)")
    func systemPickWinsTies() {
        let otherEnhanced = Self.voice("aaa.fr-FR.Autre", "fr-FR", 2)
        #expect(best("fr-FR", pick: siriFR, [otherEnhanced, siriFR]) == siriFR.identifier)
    }

    @Test("Voix fantaisie et voix personnelle ne sont jamais prises, même de meilleure qualité")
    func noveltyAndPersonalExcluded() {
        let novelty = Self.voice("novelty.fr-FR.Bells", "fr-FR", 3, novelty: true)
        let personal = Self.voice("personal.fr-FR.Ben", "fr-FR", 3, personal: true)
        #expect(best("fr-FR", pick: thomas, [thomas, novelty, personal]) == thomas.identifier)
    }

    @Test("Une autre langue n'est jamais prise, même de meilleure qualité")
    func otherLanguageExcluded() {
        let english = Self.voice("premium.en-US.Ava", "en-US", 3)
        #expect(best("fr-FR", pick: thomas, [thomas, english]) == thomas.identifier)
    }

    @Test("La région demandée passe avant la qualité (fr-FR améliorée plutôt que fr-CA premium)")
    func regionBeforeQuality() {
        #expect(best("fr-FR", pick: thomas, [thomas, premiumCA, siriFR]) == siriFR.identifier)
    }

    @Test("Aucune meilleure voix dans la région : une meilleure voix de la même langue est prise")
    func otherRegionWhenNothingBetterLocally() {
        #expect(best("fr-FR", pick: thomas, [thomas, enhancedCA]) == enhancedCA.identifier)
    }

    @Test("Code sans région : la région de la voix du système sert de préférence")
    func baseCodeUsesSystemPickRegion() {
        #expect(best("fr", pick: thomas, [thomas, premiumCA, siriFR]) == siriFR.identifier)
    }

    @Test("Pas de voix du système : la meilleure de la langue, résultat stable quel que soit l'ordre")
    func noSystemPickIsDeterministic() {
        let a = Self.voice("b.en-GB.Daniel", "en-GB", 2)
        let b = Self.voice("a.en-US.Ava", "en-US", 2)
        let low = Self.voice("c.en-US.Fred", "en-US", 1)
        #expect(best("en", pick: nil, [a, b, low]) == b.identifier)
        #expect(best("en", pick: nil, [low, b, a]) == b.identifier)
    }

    @Test("Pas de voix du système et aucune voix de la langue : rien (le système prend sa voix par défaut)")
    func nothingInstalled() {
        #expect(best("de-DE", pick: nil, [thomas, siriFR]) == nil)
    }

    @Test("Codes avec souligné ou casse différente : même langue, même région")
    func normalisesCodes() {
        let underscored = Self.voice("enhanced.fr_FR.Marie", "fr_fr", 2)
        #expect(best("FR_fr", pick: thomas, [thomas, underscored]) == underscored.identifier)
    }

    @Test("Vraies voix de cette machine : la voix choisie est installée et jamais moins bonne que celle du système")
    func realVoicesNeverWorse() throws {
        let installed = AVSpeechSynthesisVoice.speechVoices()
        let system = try #require(AVSpeechSynthesisVoice(language: "fr-FR"), "aucune voix française sur cette machine")
        let chosen = try #require(SpeechVoiceResolver.systemVoice(for: "fr-FR"))
        #expect(installed.contains { $0.identifier == chosen.identifier })
        #expect(chosen.quality.rawValue >= system.quality.rawValue)
        #expect(chosen.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice]))
    }
}
