//
//  SpeakAnswerButtons.swift
//  Triva
//
//  Chantier 2.7 (mission D) : les boutons « Écouter la réponse » et « Arrêter la lecture », posés dans
//  `AnswerActionsRow` à côté de Copier et Partager. Même style que ces deux-là (icône seule, encre secondaire,
//  cible 44 pt sur iOS, 28 pt sur Mac, infobulle sur Mac). Aucun verre, aucune couleur d'accent : DESIGN.md.
//
//  L'état lu est celui de `SpeechPlaybackCenter.shared` (`@Observable`) : ce petit sous-ensemble de vue est le seul
//  à le lire, donc `MessageBubbleView` (comparé par `==`) n'a pas à changer pour que le bouton se mette à jour.
//

import SwiftUI

struct SpeakAnswerButtons: View {
    let answer: SpeakableAnswer
    let minimumSide: CGFloat

    private let center = SpeechPlaybackCenter.shared

    var body: some View {
        let state = center.state(for: answer.answerID)
        let primary = SpeakAnswerPresentation.primary(for: state)

        Button {
            switch SpeakAnswerPresentation.tapAction(for: state) {
            case .play: center.play(answerID: answer.answerID, tldr: answer.tldr, body: answer.body)
            case .togglePause: center.togglePause(answerID: answer.answerID)
            }
        } label: {
            Label(primary.title, systemImage: primary.symbolName)
                .labelStyle(.iconOnly)
                .frame(minWidth: minimumSide, minHeight: minimumSide)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(primary.identifier)
        #if os(macOS)
        .help(primary.title)
        #endif

        if SpeakAnswerPresentation.showsStop(for: state) {
            let stop = SpeakAnswerPresentation.stop
            Button {
                center.stop(answerID: answer.answerID)
            } label: {
                Label(stop.title, systemImage: stop.symbolName)
                    .labelStyle(.iconOnly)
                    .frame(minWidth: minimumSide, minHeight: minimumSide)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(stop.identifier)
            #if os(macOS)
            .help(stop.title)
            #endif
        }
    }
}

// MARK: - Cycle de vie de la lecture

private struct SpeechPlaybackLifecycle: ViewModifier {
    let answerID: UUID
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { SpeechPresenceTracker.shared.appeared(answerID) }
            .onDisappear { SpeechPresenceTracker.shared.disappeared(answerID) }
            .onChange(of: scenePhase) { _, phase in
                let center = SpeechPlaybackCenter.shared
                let isSpeaking = center.state(for: answerID) == .speaking
                if SpeechBackgroundPause.shouldPause(on: phase, isThisAnswerSpeaking: isSpeaking) {
                    center.pause()
                }
            }
    }
}

extension View {
    /// Relie une rangée de boutons de lecture à la vie de sa réponse : la lecture s'arrête quand la réponse
    /// disparaît de l'écran (après un court délai, voir `SpeechPresenceTracker`) et se met en pause quand l'app
    /// passe en arrière-plan (iPhone, iPad). À poser sur une vue STABLE, jamais dans une alternative de `ViewThatFits`.
    func speechPlaybackLifecycle(for answerID: UUID) -> some View {
        modifier(SpeechPlaybackLifecycle(answerID: answerID))
    }
}
