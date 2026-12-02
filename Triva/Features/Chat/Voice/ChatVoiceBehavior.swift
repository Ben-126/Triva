//
//  ChatVoiceBehavior.swift
//  Triva
//
//  Chantier 2.7 (mission C) : tout ce que `ChatView` branche pour la voix, sorti de son fichier (limite de 800 lignes).
//  - le brouillon change : le contrôleur le sait (« dicté » / « tapé », erreur affichée) ;
//  - une réponse se génère : la dictée s'arrête (le micro ne reste jamais ouvert pour rien) ;
//  - l'app passe en arrière-plan (iPhone, iPad) : la lecture se met en pause, la dictée s'arrête en gardant le texte.
//    Sur Mac rien n'est suspendu. Seul `.background` compte : `.inactive` survient pendant l'invite du micro ;
//  - lecture automatique de la réponse à une question dictée, si le réglage est allumé (décision pure : `DictatedAnswerReading`).
//  Sans contrôleur (aperçus), le modificateur ne fait rien. Limite connue : si `ChatView` est démontée (autre onglet), la
//  pause d'arrière-plan n'a pas lieu ici.
//

import SwiftUI

/// Identité et état du dernier message : change quand une réponse apparaît ou change d'état.
private struct LastMessageKey: Equatable {
    let id: UUID
    let status: ChatViewModel.Message.Status
}

struct ChatVoiceBehavior: ViewModifier {
    let viewModel: ChatViewModel
    let dictation: DictationController?
    let draftText: String

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverRunning

    private var lastMessageKey: LastMessageKey? {
        viewModel.messages.last.map { LastMessageKey(id: $0.id, status: $0.status) }
    }

    func body(content: Content) -> some View {
        guard let dictation else { return AnyView(content) }
        return AnyView(
            content
                .onChange(of: draftText) { _, newValue in dictation.draftTextDidChange(newValue) }
                .onChange(of: viewModel.isGenerating) { _, generating in
                    if generating { dictation.stop() }
                }
                .onChange(of: scenePhase) { _, phase in
                    #if os(iOS)
                    if phase == .background { dictation.sceneEnteredBackground() }
                    #endif
                }
                .onChange(of: lastMessageKey) { readDictatedAnswerIfNeeded(dictation) }
        )
    }

    private func readDictatedAnswerIfNeeded(_ dictation: DictationController) {
        guard let message = viewModel.messages.last else { return }
        let decision = DictatedAnswerReading.decide(
            pendingAnswerID: dictation.pendingSpokenQuestion,
            answerID: message.id,
            isAssistant: message.role == .assistant,
            status: message.status,
            setting: VoicePreferences().isAutoReadEnabled,
            isVoiceOverRunning: isVoiceOverRunning,
            isSceneActive: scenePhase == .active
        )
        switch decision {
        case .ignore, .wait:
            break
        case .discard:
            dictation.clearPendingSpokenQuestion()
        case .read:
            dictation.clearPendingSpokenQuestion()
            SpeechPlaybackCenter.shared.play(answerID: message.id, tldr: message.segments.tldr, body: message.segments.body)
        }
    }
}

extension View {
    /// Branchements voix de l'écran de chat (voir `ChatVoiceBehavior`).
    func chatVoiceBehavior(viewModel: ChatViewModel, dictation: DictationController?, draftText: String) -> some View {
        modifier(ChatVoiceBehavior(viewModel: viewModel, dictation: dictation, draftText: draftText))
    }
}
