//
//  DictationStatusLine.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §4.1 et §4.2 : ce que la barre de saisie montre de la dictée. La présentation est pure
//  (`DictationPresentation`, testée) ; la vue pose une ligne sobre sous la barre : « Préparation de la dictée… » avec une
//  progression, ou l'erreur en clair (pas d'alerte). DESIGN.md : couleurs sémantiques, police système, grille de 4,
//  aucun halo ni transparence.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Présentation (logique pure, testable)

nonisolated enum DictationStatusContent: Equatable, Sendable {
    case preparing(progress: Double?)
    case failure(message: String, offersSettings: Bool)
}

nonisolated enum DictationPresentation {
    /// Textes visibles : « à valider par Ben ».
    static let preparingText = "Préparation de la dictée…"
    static let listeningPlaceholder = "Je t'écoute…"
    static let idlePlaceholder = "Pose ta question…"
    static let listeningValue = "J'écoute"
    /// Posée une seule fois, à la fin de l'écoute : une annonce pendant l'écoute serait transcrite dans la question.
    static let finishedAnnouncement = "Dictée terminée"
    static let openSettingsTitle = "Ouvrir Réglages"

    static func statusContent(for state: DictationState) -> DictationStatusContent? {
        switch state {
        case .preparingModel(let progress):
            .preparing(progress: progress)
        case .failed(let failure):
            .failure(message: failure.message, offersSettings: failure.offersSettingsLink)
        case .idle, .requestingPermission, .listening, .finishing:
            nil
        }
    }

    static func placeholder(for state: DictationState) -> String {
        state.isListening ? listeningPlaceholder : idlePlaceholder
    }

    static func accessibilityValue(for state: DictationState) -> String {
        state.isListening ? listeningValue : ""
    }

    static func showsWaveform(for state: DictationState) -> Bool {
        state.isListening
    }
}

// MARK: - Vue

/// Ligne d'état de la dictée, sous la barre de saisie. Rien quand il n'y a rien à dire.
struct DictationStatusLine: View {
    let state: DictationState

    @Environment(\.openURL) private var openURL

    var body: some View {
        if let content = DictationPresentation.statusContent(for: state) {
            switch content {
            case .preparing(let progress):
                preparing(progress)
            case .failure(let message, let offersSettings):
                failure(message, offersSettings: offersSettings)
            }
        }
    }

    private func preparing(_ progress: Double?) -> some View {
        HStack(spacing: 8) {
            if let progress {
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(DictationPresentation.preparingText)
                .font(.footnote)
                .foregroundStyle(MessageBubbleView.legendStyle)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chat.dictationStatus")
    }

    private func failure(_ message: String, offersSettings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message)
                .font(.footnote)
                .foregroundStyle(MessageBubbleView.legendStyle)
                .fixedSize(horizontal: false, vertical: true)
            if offersSettings, let url = Self.settingsURL {
                Button(DictationPresentation.openSettingsTitle) { openURL(url) }
                    .font(.footnote)
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("chat.dictationOpenSettings")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.dictationStatus")
    }

    /// iOS : les réglages de l'app. Mac : le volet Micro de Confidentialité (adresse NON VÉRIFIÉE sur un Mac réel).
    private static var settingsURL: URL? {
        #if os(iOS)
        URL(string: UIApplication.openSettingsURLString)
        #else
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        #endif
    }
}
