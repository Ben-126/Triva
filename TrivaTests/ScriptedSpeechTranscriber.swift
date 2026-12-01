//
//  ScriptedSpeechTranscriber.swift
//  TrivaTests
//
//  Faux `SpeechTranscribing` qui rejoue un scénario, sans micro ni modèle. Réutilisable par les
//  tests du contrôleur de dictée (mission C).
//

import Foundation
@testable import Triva

/// Une étape d'un scénario de dictée.
enum DictationScript: Sendable, Equatable {
    /// Émet un morceau de texte.
    case chunk(String, isFinal: Bool)
    /// Termine le flux avec cette erreur.
    case fail(DictationFailure)
    /// Suspend le scénario jusqu'à `stop()` ou `cancel()` (le micro « écoute » encore).
    case waitForStop
    /// Termine proprement le flux.
    case finish
}

/// Joue un scénario. `stop()` relance les étapes restantes (les derniers résultats arrivent après l'arrêt,
/// comme avec le vrai analyseur qui finalise), `cancel()` coupe tout sans plus rien émettre.
actor ScriptedSpeechTranscriber: SpeechTranscribing {
    private let readiness: DictationReadiness
    private let prepareFailure: DictationFailure?
    private var script: [DictationScript]

    private(set) var preparedLocale: Locale?
    private(set) var installCount = 0
    private(set) var transcribeCount = 0
    private(set) var stopCount = 0
    private(set) var cancelCount = 0

    private var stopSignaled = false
    private var cancelled = false
    private var waiter: CheckedContinuation<Void, Never>?

    init(script: [DictationScript], readiness: DictationReadiness = .ready, prepareFailure: DictationFailure? = nil) {
        self.script = script
        self.readiness = readiness
        self.prepareFailure = prepareFailure
    }

    func prepare(locale: Locale) async throws -> DictationReadiness {
        preparedLocale = locale
        if let prepareFailure { throw prepareFailure }
        return readiness
    }

    func installModel(progress: @escaping @Sendable (Double) -> Void) async throws {
        installCount += 1
        progress(0.5)
        progress(1)
    }

    func transcribe() async throws -> AsyncThrowingStream<DictationChunk, any Error> {
        transcribeCount += 1
        let steps = script
        return AsyncThrowingStream { continuation in
            let task = Task { await self.play(steps, into: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func stop() async {
        stopCount += 1
        stopSignaled = true
        resumeWaiter()
    }

    func cancel() async {
        cancelCount += 1
        cancelled = true
        resumeWaiter()
    }

    private func resumeWaiter() {
        waiter?.resume()
        waiter = nil
    }

    private func waitUntilStopped() async {
        if stopSignaled || cancelled { return }
        await withCheckedContinuation { waiter = $0 }
    }

    private func play(_ steps: [DictationScript], into continuation: AsyncThrowingStream<DictationChunk, any Error>.Continuation) async {
        for step in steps {
            if cancelled || Task.isCancelled {
                continuation.finish()
                return
            }
            switch step {
            case .chunk(let text, let isFinal):
                continuation.yield(DictationChunk(text: text, isFinal: isFinal))
            case .fail(let failure):
                continuation.finish(throwing: failure)
                return
            case .waitForStop:
                await waitUntilStopped()
            case .finish:
                continuation.finish()
                return
            }
        }
        continuation.finish()
    }
}
