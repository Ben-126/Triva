//
//  ThinkBoxSpokenDurationLocaleTests.swift
//  TrivaTests
//
//  Chantier 2.6 (C4) : le singulier de la durée lue par VoiceOver (bloc de raisonnement) dépend de la langue
//  de l'app. En français, 0 et 1 sont au singulier (« 0 seconde ») ; en anglais et en espagnol, seul 1 l'est
//  (« 0 seconds », « 0 segundos »).
//
//  Aucun catalogue de traduction n'existe encore au moment de cette mission : les mots restent donc français
//  quelle que soit la langue passée, et le test ne regarde que le CHOIX singulier/pluriel (« seconde » ou
//  « secondes »). Les mots traduits seront vérifiés par les missions suivantes.
//

import Testing
import Foundation
@testable import Triva

// Suite non isolée : `ThinkBoxPresentation` est `nonisolated`.
struct ThinkBoxSpokenDurationLocaleTests {
    private let french = Locale(identifier: "fr_FR")
    private let english = Locale(identifier: "en_US")
    private let spanish = Locale(identifier: "es_ES")

    @Test("Français : 0 et 1 au singulier, 2 au pluriel")
    func frenchAgreement() {
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 0, locale: french) == "0 seconde")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 1, locale: french) == "1 seconde")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 2, locale: french) == "2 secondes")
    }

    @Test("Anglais et espagnol : seul 1 est au singulier", arguments: [
        ("en_US", 0, "0 secondes"), ("en_US", 1, "1 seconde"), ("en_US", 2, "2 secondes"),
        ("es_ES", 0, "0 secondes"), ("es_ES", 1, "1 seconde"), ("es_ES", 2, "2 secondes"),
    ])
    func englishAndSpanishAgreement(identifier: String, seconds: Int, expected: String) {
        // Les mots sont encore français (pas de catalogue) : seul le choix de la forme est vérifié.
        #expect(ThinkBoxPresentation.spokenDuration(seconds: seconds, locale: Locale(identifier: identifier)) == expected)
    }

    @Test("Minutes : 1 minute au singulier, 2 au pluriel, quelle que soit la langue")
    func minutesAgreement() {
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 60, locale: english) == "1 minute")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 120, locale: spanish) == "2 minutes")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 65, locale: english) == "1 minute 5 secondes")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 121, locale: french) == "2 minutes 1 seconde")
    }

    @Test("Sans argument : la langue du bundle (français dans les tests)")
    func defaultLocaleKeepsFrenchAgreement() {
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 0) == "0 seconde")
        #expect(ThinkBoxPresentation.spokenDuration(seconds: 12) == "12 secondes")
    }

    @Test("Aucune langue de bundle connue : anglais (comme le système), jamais le français")
    func emptyPreferredLocalizationsFallBackToEnglish() {
        #expect(ThinkBoxPresentation.locale(forPreferredLocalizations: []).language.languageCode == .english)
        #expect(ThinkBoxPresentation.locale(forPreferredLocalizations: ["es"]).language.languageCode == .spanish)
        #expect(ThinkBoxPresentation.locale(forPreferredLocalizations: ["fr", "en"]).language.languageCode == .french)
    }
}
