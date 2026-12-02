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
