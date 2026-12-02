//
//  LocalDataEraserSpeechTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission D) : « Tout effacer » arrête la lecture à voix haute, en premier, même si une étape échoue.
//

import Foundation
import Testing
@testable import Triva

@MainActor
private final class OrderRecorder {
    var events: [String] = []
}

@MainActor
private struct RecordingDeleter: AllDeleting {
    let recorder: OrderRecorder
    let name: String
    var fails = false
    struct Failure: Error {}
    func deleteAll() throws {
        recorder.events.append(name)
        if fails { throw Failure() }
    }
}

@Suite("Tout effacer : lecture à voix haute")
@MainActor
struct LocalDataEraserSpeechTests {
    private func makeEraser(
        recorder: OrderRecorder,
        historyFails: Bool = false,
        stopSpeech: @escaping @MainActor () -> Void
    ) -> LocalDataEraser {
        LocalDataEraser(
            chatHistory: RecordingDeleter(recorder: recorder, name: "history", fails: historyFails),
            favorites: RecordingDeleter(recorder: recorder, name: "favorites"),
            discoverCache: DiscoverNoCache(),
            urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
            clearBrowserData: { .completed },
            exportWaiter: nil,
            stopSpeech: stopSpeech
        )
    }

    @Test("La lecture est arrêtée une fois, AVANT toute suppression")
    func stopsFirst() async throws {
        let recorder = OrderRecorder()
        let eraser = makeEraser(recorder: recorder) { recorder.events.append("stopSpeech") }
        try await eraser.eraseAll()
        #expect(recorder.events.first == "stopSpeech")
        #expect(recorder.events.filter { $0 == "stopSpeech" }.count == 1)
        #expect(recorder.events.contains("history"))
    }

    @Test("La lecture est arrêtée même quand une étape échoue (effacement incomplet)")
    func stopsEvenWhenIncomplete() async {
        let recorder = OrderRecorder()
        let eraser = makeEraser(recorder: recorder, historyFails: true) { recorder.events.append("stopSpeech") }
        await #expect(throws: LocalDataEraseError.self) { try await eraser.eraseAll() }
        #expect(recorder.events.first == "stopSpeech")
    }

    @Test("Avec le centre réel (faux synthétiseur) : la réponse lue disparaît, celle d'une autre fenêtre aussi")
    func stopsTheRealCenter() async throws {
        let synth = FakeSpeechSynthesizer()
        let center = SpeechPlaybackCenter(synthesizer: synth, languageResolver: { _ in "fr-FR" })
        center.play(answerID: UUID(), utterances: ["Un texte en cours de lecture."])
        let recorder = OrderRecorder()
        let eraser = makeEraser(recorder: recorder) { center.stop() }
        try await eraser.eraseAll()
        #expect(center.current == nil)
        #expect(synth.stopCalls >= 1)
    }
}
