//
//  AnswerActionsRow.swift
//  Triva
//
//  Copier, Partager et Écouter sous une réponse terminée (mission C5, décision de Ben ; lecture : chantier 2.7). Discrets, au style
//  du bouton favori (icône seule, encre secondaire, cible 44 pt sur iOS) ; libellés VoiceOver.
//  Le texte a déjà reçu la mention « générée par IA » (`AnswerShareText`). Mac et iPad : une poignée de
//  glisser (`AnswerDragHandle`) emporte ce même texte vers une autre app.
//

import SwiftUI

struct AnswerActionsRow: View {
    /// Texte déjà marqué (`AnswerShareText.text`).
    let text: String
    /// La réponse à lire à voix haute (chantier 2.7). `nil` : pas de boutons de lecture (détail d'un favori, aperçus).
    var speech: SpeakableAnswer?
    @State private var justCopied = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    #if os(iOS)
    private static let minimumSide: CGFloat = 44
    #else
    private static let minimumSide: CGFloat = 28
    #endif

    var body: some View {
        actions
            .foregroundStyle(.secondary)
            .modifier(OptionalPlaybackLifecycle(answerID: speech?.answerID))
        // Pas de `.help` ici : sur Mac, une infobulle posée sur le conteneur est héritée par TOUS ses boutons
        // (aide d'accessibilité « Copier la réponse » sur Partager et Glisser, constaté le 24/11, mission F4).
        // Chaque bouton porte la sienne.
    }

    /// Une ligne ; à AX3 et plus (ou si la largeur manque), deux : Copier, Partager, Glisser / Écouter, Arrêter.
    @ViewBuilder
    private var actions: some View {
        if speech != nil, AnswerActionsLayout.usesTwoRows(for: dynamicTypeSize) {
            twoRows
        } else if speech != nil {
            ViewThatFits(in: .horizontal) {
                oneRow
                twoRows
            }
        } else {
            oneRow
        }
    }

    private var oneRow: some View {
        HStack(spacing: 4) {
            copyAndShare
            speakButtons
            AnswerDragHandle(text: text)
        }
    }

    private var twoRows: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                copyAndShare
                AnswerDragHandle(text: text)
            }
            HStack(spacing: 4) { speakButtons }
        }
    }

    @ViewBuilder
    private var speakButtons: some View {
        if let speech {
            SpeakAnswerButtons(answer: speech, minimumSide: Self.minimumSide)
        }
    }

    @ViewBuilder
    private var copyAndShare: some View {
        Button(action: copy) {
            Label(
                justCopied ? AnswerShareText.copiedTitle : AnswerShareText.copyTitle,
                systemImage: justCopied ? "checkmark" : "doc.on.doc"
            )
            .labelStyle(.iconOnly)
            .frame(minWidth: Self.minimumSide, minHeight: Self.minimumSide)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chat.copyAnswer")
        #if os(macOS)
        .help(justCopied ? AnswerShareText.copiedTitle : AnswerShareText.copyTitle)
        #endif

        ShareLink(item: text) {
            Label(AnswerShareText.shareTitle, systemImage: "square.and.arrow.up")
                .labelStyle(.iconOnly)
                .frame(minWidth: Self.minimumSide, minHeight: Self.minimumSide)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chat.shareAnswer")
        #if os(macOS)
        .help(AnswerShareText.shareTitle)
        #endif
    }

    private func copy() {
        AnswerPasteboard.copy(text)
        justCopied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            justCopied = false
        }
    }
}

/// Sans réponse à lire (détail d'un favori, aperçus), aucun suivi de cycle de vie.
private struct OptionalPlaybackLifecycle: ViewModifier {
    let answerID: UUID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let answerID {
            content.speechPlaybackLifecycle(for: answerID)
        } else {
            content
        }
    }
}
