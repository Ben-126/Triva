//
//  SpeakAnswerPresentationTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission D) : boutons de lecture sous une réponse. États, libellés VoiceOver (ordre : Écouter,
//  Mettre en pause, Reprendre), bouton d'arrêt, geste du bouton principal, mise en page aux très grandes tailles
//  de texte, pause en arrière-plan.
//

import SwiftUI
import Testing
@testable import Triva

@Suite("Boutons de lecture : présentation")
@MainActor
struct SpeakAnswerPresentationTests {
    @Test("Rien n'est lu : « Écouter la réponse », haut-parleur, pas de bouton d'arrêt")
    func idle() {
        let control = SpeakAnswerPresentation.primary(for: nil)
        #expect(control.title == "Écouter la réponse")
        #expect(control.symbolName == "speaker.wave.2")
        #expect(control.identifier == "chat.speakAnswer")
        #expect(!SpeakAnswerPresentation.showsStop(for: nil))
    }

    @Test("En lecture : « Mettre en pause », et le bouton d'arrêt apparaît")
    func speaking() {
        let control = SpeakAnswerPresentation.primary(for: .speaking)
        #expect(control.title == "Mettre en pause")
        #expect(control.symbolName == "pause.fill")
        #expect(SpeakAnswerPresentation.showsStop(for: .speaking))
    }

    @Test("En pause : « Reprendre », et le bouton d'arrêt reste là")
    func paused() {
        let control = SpeakAnswerPresentation.primary(for: .paused)
        #expect(control.title == "Reprendre")
        #expect(control.symbolName == "play.fill")
        #expect(SpeakAnswerPresentation.showsStop(for: .paused))
    }

    @Test("Le bouton d'arrêt : libellé, symbole, identifiant")
    func stopControl() {
        let stop = SpeakAnswerPresentation.stop
        #expect(stop.title == "Arrêter la lecture")
        #expect(stop.symbolName == "stop.fill")
        #expect(stop.identifier == "chat.stopSpeaking")
    }

    @Test("Les trois libellés du bouton principal sont différents entre eux et de Copier / Partager")
    func titlesAreDistinct() {
        let titles = [nil, SpeechPlaybackCenter.PlaybackState.speaking, .paused]
            .map { SpeakAnswerPresentation.primary(for: $0).title }
            + [SpeakAnswerPresentation.stop.title, AnswerShareText.copyTitle, AnswerShareText.shareTitle]
        #expect(Set(titles).count == titles.count)
    }

    @Test("Aucun libellé ne parle d'IA (décision de Ben : pas de mention à l'oral ni dans les gestes)")
    func noAIWording() {
        let all = [nil, SpeechPlaybackCenter.PlaybackState.speaking, .paused]
            .map { SpeakAnswerPresentation.primary(for: $0).title } + [SpeakAnswerPresentation.stop.title]
        for title in all { #expect(!title.localizedCaseInsensitiveContains("IA")) }
    }

    @Test("Geste du bouton principal : lancer quand rien n'est lu, pause/reprise sinon")
    func tapActions() {
        #expect(SpeakAnswerPresentation.tapAction(for: nil) == .play)
        #expect(SpeakAnswerPresentation.tapAction(for: .speaking) == .togglePause)
        #expect(SpeakAnswerPresentation.tapAction(for: .paused) == .togglePause)
    }

    // MARK: - Très grand texte

    @Test("Une seule rangée jusqu'à AX2, deux rangées à partir de AX3", arguments: [
        (DynamicTypeSize.xSmall, false), (.large, false), (.xxxLarge, false),
        (.accessibility1, false), (.accessibility2, false),
        (.accessibility3, true), (.accessibility4, true), (.accessibility5, true),
    ])
    func layoutRule(size: DynamicTypeSize, twoRows: Bool) {
        #expect(AnswerActionsLayout.usesTwoRows(for: size) == twoRows)
    }

    // MARK: - Arrière-plan

    @Test("Pause seulement en entrant en arrière-plan, quand CETTE réponse est lue, et là où la plateforme le veut", arguments: [
        (ScenePhase.background, true, true, true),
        (.background, true, false, false),   // Mac : la lecture continue
        (.background, false, true, false),   // une autre réponse (ou rien) est lue
        (.inactive, true, true, false),      // centre de contrôle, sélecteur d'apps : on attend
        (.active, true, true, false),
    ])
    func backgroundPause(phase: ScenePhase, isSpeaking: Bool, platformPauses: Bool, expected: Bool) {
        let result = SpeechBackgroundPause.shouldPause(
            on: phase, isThisAnswerSpeaking: isSpeaking, platformPausesInBackground: platformPauses
        )
        #expect(result == expected)
    }

    @Test("Réglage de la plateforme : iOS met en pause, le Mac non (spec §1)")
    func platformDefault() {
        #if os(iOS)
        #expect(SpeechBackgroundPause.platformPausesInBackground)
        #else
        #expect(!SpeechBackgroundPause.platformPausesInBackground)
        #endif
    }
}
