//
//  MLXProviderPoolCancellationTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation
import Synchronization
import Testing
@testable import Triva

/// Stop pendant le chargement (ou le téléchargement) du modèle MLX : l'appelant annulé doit rendre la main tout
/// de suite, sans casser le chargement partagé des autres fenêtres ni laisser la file prise.
@Suite("MLXProviderPool : Stop pendant le chargement")
@MainActor
struct MLXProviderPoolCancellationTests {
    private let windowA = UUID()
    private let windowB = UUID()

    /// Issue d'une attente, lue par le test sans bloquer s'il n'y en a pas encore.
    @MainActor
    final class Outcome {
        private(set) var value: String?

        func watch(_ task: Task<any PoolableLocalModel, any Error>) {
            Task { @MainActor in
                do {
                    _ = try await task.value
                    self.value = "model"
                } catch is CancellationError {
                    self.value = "cancelled"
                } catch {
                    self.value = "error"
                }
            }
        }
    }

    @Test("Stop pendant le chargement -> CancellationError rapide, le chargement finit et la file reste libre")
    func cancelledCallerStopsWaitingAtOnce() async throws {
        let pool = MLXProviderPool(selection: makePoolSelection(selected: "small"))
        let log = PoolEventLog()
        let gate = TestGate()
        let fake = FakeLocalModel(name: "small", log: log, loadGate: gate)
        let windowA = windowA

        let waiting = Task { try await pool.preparedModel(id: "small", requester: windowA) { fake } }
        #expect(await waitForPool { await log.events.contains("load small start") })
        let outcome = Outcome()
        outcome.watch(waiting)

        waiting.cancel()
        let stoppedQuickly = await waitForPool(timeout: .seconds(2)) { outcome.value != nil }
        await gate.open()
        #expect(stoppedQuickly)
        #expect(await waitForPool { outcome.value != nil })
        #expect(outcome.value == "cancelled")

        // Le chargement partagé n'est pas abandonné : le modèle (celui de la sélection) reste résident.
        #expect(await waitForPool { pool.isResident("small") })
        #expect(fake.loadCount == 1)
        // Aucun tour oublié : une génération passe aussitôt.
        let model = try await pool.preparedModel(id: "small", requester: windowA) { FakeLocalModel(name: "other") }
        #expect(model === fake)
        #expect(try await pool.generator(for: model, requester: windowA).generate(prompt: "a") == "small:a")
    }

    @Test("Deux fenêtres attendent le même chargement, l'une fait Stop -> l'autre reçoit le modèle")
    func otherCallerStillGetsTheModel() async throws {
        let pool = MLXProviderPool(selection: makePoolSelection(selected: "small"))
        let log = PoolEventLog()
        let gate = TestGate()
        let fake = FakeLocalModel(name: "small", log: log, loadGate: gate)
        let counter = MakeCounter()
        let windowA = windowA
        let windowB = windowB

        let first = Task { try await pool.preparedModel(id: "small", requester: windowA) { counter.make(fake) } }
        #expect(await waitForPool { await log.events.contains("load small start") })
        let second = Task {
            try await pool.preparedModel(id: "small", requester: windowB) { counter.make(FakeLocalModel(name: "other")) }
        }
        let firstOutcome = Outcome()
        firstOutcome.watch(first)
        let secondOutcome = Outcome()
        secondOutcome.watch(second)
        try await Task.sleep(for: .milliseconds(50))

        second.cancel()
        let stoppedQuickly = await waitForPool(timeout: .seconds(2)) { secondOutcome.value != nil }
        #expect(firstOutcome.value == nil)
        await gate.open()
        #expect(stoppedQuickly)
        #expect(await waitForPool { secondOutcome.value != nil })
        #expect(secondOutcome.value == "cancelled")

        let model = try await first.value
        #expect(model === fake)
        #expect(counter.count == 1)
        #expect(fake.loadCount == 1)
        #expect(pool.isResident("small"))
    }

    // MARK: - Stop pendant une réponse en flux : le tour attend la vraie fin de la génération interne

    @Test("Stop pendant le flux -> la fenêtre suivante attend la vraie fin de la génération interne")
    func turnWaitsForInnerGenerationEnd() async throws {
        let pool = MLXProviderPool(selection: makePoolSelection(selected: "slow"))
        let innerGate = TestGate()
        let slow = SlowStopModel(innerGate: innerGate)
        let model = try await pool.preparedModel(id: "slow", requester: windowA) { slow }
        let generatorA = pool.generator(for: model, requester: windowA)
        let generatorB = pool.generator(for: model, requester: windowB)

        let streamA = Task {
            for try await _ in generatorA.streamGenerate(prompt: "a") {}
        }
        #expect(await waitForPool { slow.counters.innerRunning })
        let answerB = Task { try await generatorB.generate(prompt: "b") }
        #expect(await waitForPool { pool.isWaitingForAnotherWindow(windowB) })

        streamA.cancel()
        try await Task.sleep(for: .milliseconds(300))
        #expect(slow.counters.generations == 0)

        await innerGate.open()
        #expect(try await answerB.value == "slow:b")
        #expect(!slow.counters.overlapped)
    }

    @Test("Stop pendant le flux, génération interne bloquée -> le tour est rendu après la grâce, jamais bloqué")
    func turnIsReleasedAfterGraceEvenIfInnerNeverEnds() async throws {
        let pool = MLXProviderPool(selection: makePoolSelection(selected: "slow"))
        let innerGate = TestGate()
        let slow = SlowStopModel(innerGate: innerGate)
        let model = try await pool.preparedModel(id: "slow", requester: windowA) { slow }
        let generatorA = pool.generator(for: model, requester: windowA)
        let generatorB = pool.generator(for: model, requester: windowB)

        let streamA = Task {
            for try await _ in generatorA.streamGenerate(prompt: "a") {}
        }
        #expect(await waitForPool { slow.counters.innerRunning })
        let answerB = Task { try await generatorB.generate(prompt: "b") }
        #expect(await waitForPool { pool.isWaitingForAnotherWindow(windowB) })

        streamA.cancel()
        #expect(await waitForPool(timeout: .seconds(5)) { slow.counters.generations == 1 })
        #expect(try await answerB.value == "slow:b")
        await innerGate.open()
    }
}

/// Compteurs de `SlowStopModel`.
struct SlowStopCounters {
    var innerRunning = false
    var generations = 0
    /// Une génération a commencé pendant que la précédente tournait encore.
    var overlapped = false
}

/// Double dont le flux, comme MLX, continue après un Stop jusqu'à ce que `innerGate` s'ouvre (fin de l'étape en
/// cours), puis signale sa vraie fin par `onFinish`.
final class SlowStopModel: PoolableLocalModel, GenerationEndReporting, Sendable {
    private let innerGate: TestGate
    private let state = Mutex(SlowStopCounters())

    init(innerGate: TestGate) {
        self.innerGate = innerGate
    }

    var counters: SlowStopCounters { state.withLock { $0 } }

    func loadIntoMemory() async throws {}
    func unloadFromMemory() async {}

    func generate(prompt: String) async throws -> String {
        state.withLock {
            $0.generations += 1
            if $0.innerRunning { $0.overlapped = true }
        }
        return "slow:\(prompt)"
    }

    func generate(prompt: String, onFinish: @escaping @Sendable () -> Void) async throws -> String {
        defer { onFinish() }
        return try await generate(prompt: prompt)
    }

    func streamGenerate(prompt: String) -> AsyncThrowingStream<String, Error> {
        streamGenerate(prompt: prompt, onFinish: {})
    }

    func streamGenerate(prompt: String, onFinish: @escaping @Sendable () -> Void) -> AsyncThrowingStream<String, Error> {
        let innerGate = innerGate
        return AsyncThrowingStream { continuation in
            let task = Task {
                self.state.withLock { $0.innerRunning = true }
                continuation.yield("slow:\(prompt)")
                // Ignore l'annulation, comme MLX qui finit son étape.
                await innerGate.wait()
                self.state.withLock { $0.innerRunning = false }
                continuation.finish()
                onFinish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
