//
//  VoicePreferencesTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : le réglage « Lire les réponses aux questions dictées », ÉTEINT par défaut (choix de Ben).
//

import Foundation
import Testing
@testable import Triva

@Suite("Préférences de la voix")
struct VoicePreferencesTests {
    private func makeDefaults() -> (UserDefaults, String) {
        let name = "VoicePreferencesTests." + UUID().uuidString
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test("Lecture automatique : éteinte par défaut")
    func autoReadOffByDefault() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled == false)
        #expect(VoicePreferences.autoReadDefault == false)
    }

    @Test("Le réglage est mémorisé, puis peut être éteint de nouveau")
    func autoReadRoundTrip() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = VoicePreferences(defaults: defaults)
        preferences.isAutoReadEnabled = true
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled == true)
        preferences.isAutoReadEnabled = false
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled == false)
    }

    @Test("La clé est celle de la spec, dans les UserDefaults donnés")
    func keyName() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        VoicePreferences(defaults: defaults).isAutoReadEnabled = true
        #expect(VoicePreferences.autoReadKey == "voice.autoRead.enabled")
        #expect(defaults.bool(forKey: "voice.autoRead.enabled") == true)
    }

    @Test("Une valeur d'un autre type donne la valeur par défaut, jamais un « vrai » par accident")
    func wrongTypeFallsBack() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("oui", forKey: VoicePreferences.autoReadKey)
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled == false)
    }
}
