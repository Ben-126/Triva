//
//  WeatherGeocodingLanguageTests.swift
//  TrivaTests
//
//  Chantier 2.6 : le géocodage Open-Meteo suit la langue de l'app (repli anglais).
//

import Testing
@testable import Triva

@Suite("Langue du géocodage météo")
struct WeatherGeocodingLanguageTests {
    @Test("Langue gérée par Triva : reprise telle quelle", arguments: [
        (["fr"], "fr"), (["en"], "en"), (["es"], "es"), (["es-MX"], "es"), (["en_GB"], "en"),
    ])
    func supportedLanguage(preferred: [String], expected: String) {
        #expect(WeatherWidgetService.geocodingLanguage(preferred: preferred) == expected)
    }

    @Test("Langue non gérée ou absente : anglais", arguments: [["de"], ["ja-JP"], []])
    func unsupportedLanguageFallsBackToEnglish(preferred: [String]) {
        #expect(WeatherWidgetService.geocodingLanguage(preferred: preferred) == "en")
    }
}
