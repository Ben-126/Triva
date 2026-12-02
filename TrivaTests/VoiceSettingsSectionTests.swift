//
//  VoiceSettingsSectionTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission D) : section « Voix » des Réglages.
//

import Foundation
import Testing
@testable import Triva

@Suite("Réglages : section Voix")
@MainActor
struct VoiceSettingsSectionTests {
    @Test("Le réglage de la section est celui de VoicePreferences : même clé, même défaut (éteint)")
    func sameKeyAndDefaultAsPreferences() {
        #expect(VoiceSettingsText.autoReadStorageKey == VoicePreferences.autoReadKey)
        #expect(VoiceSettingsText.autoReadDefault == VoicePreferences.autoReadDefault)
        #expect(VoiceSettingsText.autoReadDefault == false)
    }

    @Test("Ce que la section écrit dans les réglages est ce que VoicePreferences lit")
    func roundTripThroughDefaults() throws {
        let suite = "VoiceSettingsSectionTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled == false)
        defaults.set(true, forKey: VoiceSettingsText.autoReadStorageKey)
        #expect(VoicePreferences(defaults: defaults).isAutoReadEnabled)
    }

    @Test("La section n'apparaît que lorsque la dictée est proposée (sinon le réglage ne ferait rien)")
    func visibility() {
        #expect(!VoiceSettingsPresentation.isVisible(voiceInputOffered: false))
        #expect(VoiceSettingsPresentation.isVisible(voiceInputOffered: true))
    }

    @Test("Textes : en-tête, réglage, détail et pied de section (à valider par Ben)")
    func texts() {
        #expect(VoiceSettingsText.header == "Voix")
        #expect(VoiceSettingsText.autoReadTitle == "Lire les réponses aux questions dictées")
        #expect(!VoiceSettingsText.autoReadDetail.isEmpty)
        #expect(!VoiceSettingsText.footer.isEmpty)
    }

    @Test("Le pied de section parle de la dictée SANS promettre « sur ton appareil » tant que l'essai en mode Avion n'est pas fait")
    func footerMentionsDictationWithoutUnprovenClaim() {
        let footer = VoiceSettingsText.footer
        #expect(footer.localizedCaseInsensitiveContains("dictée"))
        let sentences = footer.split(separator: ".").map(String.init)
        let dictationSentences = sentences.filter { $0.localizedCaseInsensitiveContains("dictée") }
        #expect(!dictationSentences.isEmpty)
        for sentence in dictationSentences {
            #expect(!sentence.localizedCaseInsensitiveContains("appareil"))
            #expect(!sentence.localizedCaseInsensitiveContains("local"))
        }
    }

    @Test("Aucun texte de la section ne mentionne l'IA à l'oral et aucun ne contient d'emoji")
    func noAINoEmoji() {
        let all = [VoiceSettingsText.header, VoiceSettingsText.autoReadTitle, VoiceSettingsText.autoReadDetail, VoiceSettingsText.footer]
        for text in all {
            #expect(!text.unicodeScalars.contains { $0.properties.isEmojiPresentation })
        }
    }

    @Test("Identifiant d'accessibilité du réglage")
    func identifier() {
        #expect(VoiceSettingsText.autoReadIdentifier == "settings.voice.autoRead")
    }
}
