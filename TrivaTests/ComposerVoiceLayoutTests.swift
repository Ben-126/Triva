//
//  ComposerVoiceLayoutTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : le très grand texte (AX5) avec la voix branchée. `ImageRenderer` mesure la mise en page
//  réelle de la barre de saisie sans interface ni approbation : taille finie et non nulle, et la ligne d'erreur
//  s'AJOUTE en hauteur (le texte passe à la ligne au lieu d'être coupé). Ce n'est PAS une vérification visuelle.
//

import SwiftUI
import Testing
@testable import Triva

@Suite("Barre de saisie : voix et très grand texte")
@MainActor
struct ComposerVoiceLayoutTests {

    private func makeController(microphone: MicrophoneAuthorization) -> DictationController {
        DictationController(
            draft: SearchDraft(),
            transcriberFactory: { ScriptedSpeechTranscriber(script: [.waitForStop]) },
            microphone: StubMicrophonePermission(status: microphone),
            localeResolver: DictationLocaleResolver(preferredLanguages: ["fr-FR"], lookup: { $0 }),
            coordinator: VoiceCoordinator(playback: SpeechPlaybackCenter(synthesizer: FakeSpeechSynthesizer(), languageResolver: { _ in "fr-FR" }), notificationCenter: NotificationCenter(), backgroundNotification: nil),
            announce: { _ in }
        )
    }

    private func height(of dictation: DictationController, size: DynamicTypeSize, voice: Bool = true) -> CGFloat? {
        struct Host: View {
            let dictation: DictationController
            let voice: Bool
            @State private var draft = ""
            @FocusState private var focused: Bool
            var body: some View {
                ChatComposerView(
                    attachmentController: FileAttachmentController(store: AttachmentStore()),
                    responseModeStore: ResponseModeSettingsStore(),
                    draft: $draft, isDraftFocused: $focused,
                    isGenerating: false, isSendDisabled: true, contentMaxWidth: nil,
                    onSend: {}, onStop: {}, dictation: dictation, voiceEnabled: voice
                )
            }
        }
        let renderer = ImageRenderer(content: Host(dictation: dictation, voice: voice).frame(width: 402).dynamicTypeSize(size))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        return CGFloat(image.height)
    }

    @Test("À AX5, la barre avec voix a une taille finie et non nulle, au repos")
    func renders() throws {
        let idle = makeController(microphone: .authorized)
        let measured = try #require(height(of: idle, size: .accessibility5))
        #expect(measured > 0 && measured < 2_000)
    }

    @Test("À AX5, la ligne d'erreur de la dictée s'ajoute en hauteur (elle passe à la ligne, rien n'est coupé)")
    func errorLineAddsHeight() async throws {
        let idle = makeController(microphone: .authorized)
        let failing = makeController(microphone: .denied)
        failing.start()
        await waitUntil("échec") { failing.state.failure != nil }
        let base = try #require(height(of: idle, size: .accessibility5))
        let withError = try #require(height(of: failing, size: .accessibility5))
        #expect(withError > base)
    }

    @Test("Sans voix branchée (drapeau faux), l'erreur n'ajoute aucune ligne : l'écran est celui d'avant")
    func voiceDisabledShowsNothing() async throws {
        let failing = makeController(microphone: .denied)
        failing.start()
        await waitUntil("échec") { failing.state.failure != nil }
        let off = try #require(height(of: failing, size: .accessibility5, voice: false))
        let idle = try #require(height(of: makeController(microphone: .authorized), size: .accessibility5, voice: false))
        #expect(off == idle)
    }
}
