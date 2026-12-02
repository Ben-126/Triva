//
//  ComposerPrimaryActionTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : le bouton principal de la barre de saisie a 4 états
//  (Envoyer, Arrêter la génération, Dicter, Arrêter la dictée). Logique pure, cas par cas.
//

import Testing
@testable import Triva

@Suite("Barre de saisie : bouton principal")
struct ComposerPrimaryActionTests {

    private func resolve(
        empty: Bool = true, generating: Bool = false, dictating: Bool = false, voice: Bool = true
    ) -> ComposerPrimaryAction {
        ComposerPrimaryAction.resolve(draftIsEmpty: empty, isGenerating: generating, isDictating: dictating, voiceEnabled: voice)
    }

    @Test("Brouillon vide, rien en cours, voix activée : le micro")
    func emptyDraftShowsMicrophone() {
        #expect(resolve() == .dictate)
    }

    @Test("Du texte dans le brouillon : Envoyer")
    func textShowsSend() {
        #expect(resolve(empty: false) == .send)
    }

    @Test("Une réponse en cours : Arrêter la génération, brouillon vide ou non")
    func generatingShowsStop() {
        #expect(resolve(generating: true) == .stop)
        #expect(resolve(empty: false, generating: true) == .stop)
    }

    @Test("Pendant la dictée : Arrêter la dictée, que le brouillon soit vide ou rempli par la dictée")
    func dictatingShowsStopDictation() {
        #expect(resolve(dictating: true) == .stopDictation)
        #expect(resolve(empty: false, dictating: true) == .stopDictation)
    }

    @Test("Le micro ouvert doit toujours pouvoir être coupé, même si une réponse se génère en même temps")
    func dictationStopWinsOverGenerationStop() {
        #expect(resolve(generating: true, dictating: true) == .stopDictation)
    }

    @Test("Voix désactivée (drapeau faux) : jamais de micro, le bouton reste celui d'avant")
    func voiceDisabledKeepsClassicButton() {
        #expect(resolve(voice: false) == .send)
        #expect(resolve(empty: false, voice: false) == .send)
        #expect(resolve(generating: true, voice: false) == .stop)
        #expect(resolve(dictating: true, voice: false) == .send)
    }

    @Test("Les 16 combinaisons sont couvertes et ne produisent jamais un micro sans voix")
    func exhaustiveCombinations() {
        for empty in [true, false] {
            for generating in [true, false] {
                for dictating in [true, false] {
                    for voice in [true, false] {
                        let action = resolve(empty: empty, generating: generating, dictating: dictating, voice: voice)
                        if !voice { #expect(!action.isVoiceAction) }
                    }
                }
            }
        }
    }

    @Test("Libellés VoiceOver, symboles et identifiants de chaque état",
          arguments: [
            (ComposerPrimaryAction.send, "Envoyer", "arrow.up", "chat.send"),
            (.stop, "Arrêter la génération", "stop.fill", "chat.send"),
            (.dictate, "Dicter la question", "mic", "chat.dictate"),
            (.stopDictation, "Arrêter la dictée", "stop.fill", "chat.dictate")
          ])
    func presentation(action: ComposerPrimaryAction, label: String, symbol: String, identifier: String) {
        #expect(action.accessibilityLabel == label)
        #expect(action.symbolName == symbol)
        #expect(action.accessibilityIdentifier == identifier)
    }

    @Test("Seuls Dicter et Arrêter la dictée sont des actions vocales")
    func voiceActions() {
        #expect(ComposerPrimaryAction.dictate.isVoiceAction)
        #expect(ComposerPrimaryAction.stopDictation.isVoiceAction)
        #expect(!ComposerPrimaryAction.send.isVoiceAction)
        #expect(!ComposerPrimaryAction.stop.isVoiceAction)
    }
}
