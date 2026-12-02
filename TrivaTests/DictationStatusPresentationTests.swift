//
//  DictationStatusPresentationTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : ce que la barre de saisie montre selon l'état de la dictée (ligne d'état,
//  texte d'attente, valeur VoiceOver). Logique pure.
//

import Testing
@testable import Triva

@Suite("Dictée : présentation")
struct DictationStatusPresentationTests {

    @Test("Aucune ligne d'état au repos, pendant la demande du micro, à l'écoute ou à la fin")
    func noLine() {
        for state in [DictationState.idle, .requestingPermission, .listening(partial: ""), .listening(partial: "bon"), .finishing] {
            #expect(DictationPresentation.statusContent(for: state) == nil)
        }
    }

    @Test("Préparation du modèle : « Préparation de la dictée… » avec la progression connue ou non")
    func preparing() {
        #expect(DictationPresentation.statusContent(for: .preparingModel(progress: nil)) == .preparing(progress: nil))
        #expect(DictationPresentation.statusContent(for: .preparingModel(progress: 0.4)) == .preparing(progress: 0.4))
        #expect(DictationPresentation.preparingText == "Préparation de la dictée…")
    }

    @Test("Chaque erreur affiche son texte et propose Réglages seulement quand c'est utile",
          arguments: DictationFailure.allCases)
    func failure(_ failure: DictationFailure) {
        let content = DictationPresentation.statusContent(for: .failed(failure))
        #expect(content == .failure(message: failure.message, offersSettings: failure.offersSettingsLink))
    }

    @Test("Texte d'attente : « Je t'écoute… » seulement à l'écoute")
    func placeholder() {
        #expect(DictationPresentation.placeholder(for: .listening(partial: "")) == "Je t'écoute…")
        #expect(DictationPresentation.placeholder(for: .listening(partial: "salut")) == "Je t'écoute…")
        for state in [DictationState.idle, .requestingPermission, .preparingModel(progress: nil), .finishing, .failed(.noSpeechHeard)] {
            #expect(DictationPresentation.placeholder(for: state) == "Pose ta question…")
        }
    }

    @Test("Valeur VoiceOver du bouton : « J'écoute » seulement à l'écoute")
    func accessibilityValue() {
        #expect(DictationPresentation.accessibilityValue(for: .listening(partial: "")) == "J'écoute")
        #expect(DictationPresentation.accessibilityValue(for: .idle) == "")
        #expect(DictationPresentation.accessibilityValue(for: .finishing) == "")
    }

    @Test("La vague ne bouge qu'à l'écoute")
    func waveform() {
        #expect(DictationPresentation.showsWaveform(for: .listening(partial: "")))
        #expect(!DictationPresentation.showsWaveform(for: .finishing))
        #expect(!DictationPresentation.showsWaveform(for: .idle))
    }

    @Test("Annonces VoiceOver : seulement après l'écoute, jamais pendant")
    func announcements() {
        #expect(DictationPresentation.finishedAnnouncement == "Dictée terminée")
    }
}
