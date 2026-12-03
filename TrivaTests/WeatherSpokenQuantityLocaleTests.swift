//
//  WeatherSpokenQuantityLocaleTests.swift
//  TrivaTests
//
//  Chantier 2.6 (C3) : l'accord singulier/pluriel de la météo lue par VoiceOver dépend de la langue de
//  l'app. En français, 0 et 1 sont au singulier (« 0 degré ») ; en anglais et en espagnol, seul 1 l'est
//  (« 0 degrees », « 0 grados »).
//

import Testing
import Foundation
@testable import Triva

// Suite non isolée, comme `WeatherWidgetPresentationTests` : la logique testée est `nonisolated`.
struct WeatherSpokenQuantityLocaleTests {
    private let french = Locale(identifier: "fr_FR")
    private let english = Locale(identifier: "en_US")
    private let spanish = Locale(identifier: "es_ES")

    @Test("Français : 0 et 1 au singulier, 2 au pluriel")
    func frenchAgreement() {
        let quantity = { (value: Int) in
            WeatherWidgetPresentation.spokenQuantity(value, singular: "degré", plural: "degrés", locale: french)
        }
        #expect(quantity(0) == "0 degré")
        #expect(quantity(1) == "1 degré")
        #expect(quantity(2) == "2 degrés")
        #expect(quantity(-1) == "moins 1 degré")
    }

    @Test("Anglais : seul 1 est au singulier", arguments: [(0, "0 degrees"), (1, "1 degree"), (2, "2 degrees")])
    func englishAgreement(value: Int, expected: String) {
        #expect(WeatherWidgetPresentation.spokenQuantity(value, singular: "degree", plural: "degrees", locale: english) == expected)
    }

    @Test("Espagnol : seul 1 est au singulier")
    func spanishAgreement() {
        let quantity = { (value: Int) in
            WeatherWidgetPresentation.spokenQuantity(value, singular: "grado", plural: "grados", locale: spanish)
        }
        #expect(quantity(0) == "0 grados")
        #expect(quantity(1) == "1 grado")
        #expect(quantity(2) == "2 grados")
    }

    @Test("Sans langue donnée, l'accord reste celui des appels existants (tests en français)")
    func defaultLocaleKeepsFrenchAgreement() {
        #expect(WeatherWidgetPresentation.spokenQuantity(0, singular: "degré", plural: "degrés") == "0 degré")
    }

    @Test("Aucune langue de bundle connue : anglais (comme le système), jamais le français")
    func emptyPreferredLocalizationsFallBackToEnglish() {
        #expect(WeatherWidgetPresentation.locale(forPreferredLocalizations: []).language.languageCode == .english)
        #expect(WeatherWidgetPresentation.locale(forPreferredLocalizations: ["es"]).language.languageCode == .spanish)
        #expect(WeatherWidgetPresentation.locale(forPreferredLocalizations: ["fr", "en"]).language.languageCode == .french)
    }
}
