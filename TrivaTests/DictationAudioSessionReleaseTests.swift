//
//  DictationAudioSessionReleaseTests.swift
//  TrivaTests
//
//  Mission MV (essai de Ben du 02/12 : Spotify ne reprend pas après une dictée). `providerWithSession` configure la
//  session audio de l'app DÈS sa création, avant que le micro s'ouvre. Une dictée abandonnée entre les deux (arrêt
//  pendant la préparation, échec du démarrage de l'analyseur) ne rendait jamais la session. Règle pure : une
//  dictée qui a touché la session la rend à sa fin, sauf si une autre fenêtre écoute encore.
//

import Foundation
import Synchronization
import Testing
@testable import Triva

@Suite("Session audio : rendue à la fin de chaque dictée qui l'a touchée")
struct DictationAudioSessionReleaseTests {

    @Test("Capture ouverte puis terminée, seule dans l'app : la session est rendue")
    func runningCaptureLastReleases() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        #expect(lease.endCapture(wasRunning: true))
    }

    @Test("Capture ouverte terminée pendant qu'une autre fenêtre écoute : la session reste")
    func runningCaptureNotLast() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        lease.acquire()
        #expect(!lease.endCapture(wasRunning: true))
        #expect(lease.endCapture(wasRunning: true))
    }

    @Test("Dictée abandonnée avant l'ouverture du micro, aucune autre capture : la session est rendue quand même")
    func abandonedBeforeMicrophoneReleases() {
        let lease = DictationAudioSessionLease()
        #expect(lease.endCapture(wasRunning: false))
    }

    @Test("Dictée abandonnée avant l'ouverture du micro pendant qu'une autre fenêtre écoute : la session reste")
    func abandonedWhileOtherWindowListens() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        #expect(!lease.endCapture(wasRunning: false))
        // L'abandon n'a pas fait baisser le compteur de l'autre fenêtre.
        #expect(lease.endCapture(wasRunning: true))
    }

    @Test("Une capture rendue deux fois ne redésactive pas et ne fait pas descendre le compteur sous zéro")
    func neverBelowZero() {
        let lease = DictationAudioSessionLease()
        lease.acquire()
        #expect(lease.endCapture(wasRunning: true))
        #expect(!lease.endCapture(wasRunning: true))
        lease.acquire()
        lease.acquire()
        #expect(!lease.endCapture(wasRunning: true))
    }

    @Test("Le transcripteur qui n'a jamais touché la session ne la rend jamais (rien à rendre, l'autre fenêtre protégée)")
    func untouchedTranscriberNeverReleases() async {
        let calls = Mutex(0)
        let lease = DictationAudioSessionLease()
        let transcriber = SystemSpeechTranscriber(audioSessionLease: lease, releaseAudioSession: { calls.withLock { $0 += 1 } })
        await transcriber.cancel()
        await transcriber.stop()
        #expect(calls.withLock { $0 } == 0)
    }
}

/// W30 (Spotify ne reprend pas après la dictée, iPhone de Ben) : une désactivation refusée par le système (objets audio
/// pas encore libérés) est réessayée une fois, sans jamais couper une dictée rouverte entre-temps.
@Suite("Session audio : nouvel essai quand la désactivation est refusée")
struct DictationAudioSessionRetryTests {
    /// Faux système : rend les réponses prévues, dans l'ordre, et compte les appels.
    private nonisolated final class ScriptedDeactivator: AudioSessionDeactivating {
        private let state: Mutex<(answers: [Bool], calls: Int)>

        init(answers: [Bool]) {
            state = Mutex((answers, 0))
        }

        var calls: Int { state.withLock { $0.calls } }

        func deactivateNotifyingOthers() -> Bool {
            state.withLock { value in
                value.calls += 1
                return value.answers.isEmpty ? true : value.answers.removeFirst()
            }
        }
    }

    @Test("Désactivation acceptée tout de suite : un seul appel, pas de nouvel essai")
    func acceptedAtOnce() {
        let deactivator = ScriptedDeactivator(answers: [true])
        let retry = DictationAudioSession.release(using: deactivator, lease: DictationAudioSessionLease())
        #expect(retry == nil)
        #expect(deactivator.calls == 1)
    }

    @Test("Désactivation refusée : un nouvel essai, qui rend la session")
    func refusedThenRetried() async {
        let deactivator = ScriptedDeactivator(answers: [false, true])
        #expect(!deactivator.deactivateNotifyingOthers())
        let released = await DictationAudioSession.retryRelease(
            using: deactivator, lease: DictationAudioSessionLease(), after: .milliseconds(1))
        #expect(released)
        #expect(deactivator.calls == 2)
    }

    @Test("Désactivation refusée : release() lance bien le nouvel essai différé")
    func releaseSchedulesTheRetry() async throws {
        let deactivator = ScriptedDeactivator(answers: [false, true])
        let retry = try #require(DictationAudioSession.release(using: deactivator, lease: DictationAudioSessionLease()))
        #expect(await retry.value)
        #expect(deactivator.calls == 2)
    }

    @Test("Une dictée a rouvert le micro avant le nouvel essai : on n'y touche pas (elle rendra la session elle-même)")
    func retrySkippedWhenMicrophoneReopened() async {
        let deactivator = ScriptedDeactivator(answers: [])
        let lease = DictationAudioSessionLease()
        lease.acquire()
        let released = await DictationAudioSession.retryRelease(using: deactivator, lease: lease, after: .milliseconds(1))
        #expect(!released)
        #expect(deactivator.calls == 0)
    }

    @Test("Le bail dit s'il reste une capture ouverte")
    func leaseReportsOpenCaptures() {
        let lease = DictationAudioSessionLease()
        #expect(!lease.hasOpenCaptures)
        lease.acquire()
        #expect(lease.hasOpenCaptures)
        _ = lease.endCapture(wasRunning: true)
        #expect(!lease.hasOpenCaptures)
    }
}
