//
//  SystemSpeechSynthesizerTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : le délégué du vrai synthétiseur et son état au repos. AUCUN test ne fait parler le
//  synthétiseur : le délégué est appelé à la main, avec des objets jamais lancés. La vraie lecture (haut-parleur,
//  pause, arrière-plan) est un essai de Ben sur appareil.
//

import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import Triva

@Suite("Synthétiseur vocal du système")
@MainActor
struct SystemSpeechSynthesizerTests {
    private final class Recorder: Sendable {
        private let events = Mutex<[SpeechSynthesisEvent]>([])
        var all: [SpeechSynthesisEvent] { events.withLock { $0 } }
        func record(_ event: SpeechSynthesisEvent) { events.withLock { $0.append(event) } }
    }

    private func makeDelegate(count: Int, id: UUID, recorder: Recorder) -> SpeechPlaybackDelegate {
        SpeechPlaybackDelegate(playbackID: id, utteranceCount: count) { recorder.record($0) }
    }

    @Test("La fin n'est annoncée qu'après la DERNIÈRE phrase")
    func finishedOnlyAfterLastUtterance() {
        let id = UUID()
        let recorder = Recorder()
        let delegate = makeDelegate(count: 3, id: id, recorder: recorder)
        let synthesizer = AVSpeechSynthesizer()
        delegate.speechSynthesizer(synthesizer, didFinish: AVSpeechUtterance(string: "un"))
        delegate.speechSynthesizer(synthesizer, didFinish: AVSpeechUtterance(string: "deux"))
        #expect(recorder.all.isEmpty)
        delegate.speechSynthesizer(synthesizer, didFinish: AVSpeechUtterance(string: "trois"))
        #expect(recorder.all == [.finished(id)])
    }

    @Test("Une seule phrase : la fin est annoncée tout de suite")
    func singleUtterance() {
        let id = UUID()
        let recorder = Recorder()
        let delegate = makeDelegate(count: 1, id: id, recorder: recorder)
        delegate.speechSynthesizer(AVSpeechSynthesizer(), didFinish: AVSpeechUtterance(string: "un"))
        #expect(recorder.all == [.finished(id)])
    }

    @Test("Une annulation est annoncée avec l'identifiant de SA lecture")
    func cancelCarriesPlaybackID() {
        let id = UUID()
        let recorder = Recorder()
        let delegate = makeDelegate(count: 2, id: id, recorder: recorder)
        delegate.speechSynthesizer(AVSpeechSynthesizer(), didCancel: AVSpeechUtterance(string: "un"))
        #expect(recorder.all == [.cancelled(id)])
    }

    @Test("Deux lectures, deux délégués : chacun garde son identifiant")
    func delegatesAreIndependent() {
        let first = UUID(), second = UUID()
        let recorder = Recorder()
        let firstDelegate = makeDelegate(count: 1, id: first, recorder: recorder)
        let secondDelegate = makeDelegate(count: 1, id: second, recorder: recorder)
        let synthesizer = AVSpeechSynthesizer()
        firstDelegate.speechSynthesizer(synthesizer, didCancel: AVSpeechUtterance(string: "a"))
        secondDelegate.speechSynthesizer(synthesizer, didFinish: AVSpeechUtterance(string: "b"))
        #expect(recorder.all == [.cancelled(first), .finished(second)])
    }

    @Test("Au repos : pause et reprise refusées, arrêt sans effet, aucune voix créée")
    func idleSynthesizer() {
        let synthesizer = SystemSpeechSynthesizer(appLanguage: "fr")
        #expect(!synthesizer.pause())
        #expect(!synthesizer.resume())
        synthesizer.stop()
        #expect(synthesizer.onEvent == nil)
    }
}
