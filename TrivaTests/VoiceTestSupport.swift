//
//  VoiceTestSupport.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : doubles de test de l'interface de la dictée. Aucun micro, aucun vrai délai.
//

import Foundation
import Testing
@testable import Triva

/// Autorisation du micro simulée : statut de départ et réponse à la demande.
nonisolated final class StubMicrophonePermission: MicrophonePermissionProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var currentStatus: MicrophoneAuthorization
    private let answer: Bool
    private var requests = 0

    init(status: MicrophoneAuthorization, answer: Bool = true) {
        currentStatus = status
        self.answer = answer
    }

    var status: MicrophoneAuthorization { lock.withLock { currentStatus } }
    var requestCount: Int { lock.withLock { requests } }

    func request() async -> Bool {
        lock.withLock {
            requests += 1
            if answer { currentStatus = .authorized }
        }
        return answer
    }
}

/// Horloge manuelle : `sleep` ne rend la main que lorsque le test fait avancer le temps.
@MainActor
final class ManualVoiceClock {
    private struct Waiter {
        let id: UUID
        let deadline: ContinuousClock.Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private(set) var now: ContinuousClock.Instant = ContinuousClock().now
    private var waiters: [Waiter] = []
    var sleeperCount: Int { waiters.count }

    func sleep(_ duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler(
            operation: { try await self.park(id: id, for: duration) },
            onCancel: { Task { @MainActor in self.cancelWaiter(id) } }
        )
    }

    private func park(id: UUID, for duration: Duration) async throws {
        let deadline = now.advanced(by: duration)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            if Task.isCancelled {
                continuation.resume(throwing: CancellationError())
            } else {
                self.waiters.append(Waiter(id: id, deadline: deadline, continuation: continuation))
            }
        }
    }

    func advance(by duration: Duration) {
        now = now.advanced(by: duration)
        let due = waiters.filter { $0.deadline <= now }
        waiters.removeAll { waiter in due.contains { $0.id == waiter.id } }
        for waiter in due { waiter.continuation.resume() }
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }
}

/// Attend qu'une condition devienne vraie (sondage coopératif avec `Task.sleep`, jamais `Task.yield()` seul).
@MainActor
func waitUntil(_ what: String, timeout: Duration = .seconds(5), sourceLocation: SourceLocation = #_sourceLocation,
               _ condition: @MainActor () async -> Bool) async {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while await !condition() {
        if ContinuousClock.now >= deadline {
            Issue.record("Délai dépassé : \(what)", sourceLocation: sourceLocation)
            return
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// Faux transcripteur piloté à la main : le test décide du moment de chaque résultat.
actor ManualSpeechTranscriber: SpeechTranscribing {
    private var continuation: AsyncThrowingStream<DictationChunk, any Error>.Continuation?
    private(set) var stopCount = 0
    private(set) var cancelCount = 0

    func prepare(locale: Locale) async throws -> DictationReadiness { .ready }
    func installModel(progress: @escaping @Sendable (Double) -> Void) async throws {}

    func transcribe() async throws -> AsyncThrowingStream<DictationChunk, any Error> {
        let (stream, continuation) = AsyncThrowingStream<DictationChunk, any Error>.makeStream()
        self.continuation = continuation
        return stream
    }

    func emit(_ text: String, isFinal: Bool) {
        continuation?.yield(DictationChunk(text: text, isFinal: isFinal))
    }

    func stop() async {
        stopCount += 1
        continuation?.finish()
    }

    func cancel() async {
        cancelCount += 1
        continuation?.finish()
    }
}
