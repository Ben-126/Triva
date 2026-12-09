//
//  PooledLocalGenerator.swift
//  Triva
//
//  Created by ben podrojsky on 19/11/2026.
//

import Foundation
import Synchronization

/// Ce que reçoit le chat d'une fenêtre MLX (mission M3) : le modèle PARTAGÉ du pool, derrière la
/// file d'attente. Chaque appel (classement de la question, réponse, suggestions) attend son tour,
/// travaille, puis rend le tour sur TOUS les chemins — fin, erreur, Stop.
///
/// Isolation : le compilateur traite ces méthodes comme isolées au main actor (il accepte l'appel
/// synchrone de `pool.endGeneration`, constaté au build du 19/11), comme le reste du chat. Sans
/// coût : la génération elle-même tourne dans l'acteur `MLXProvider`, ici on ne fait que prendre le
/// tour, relayer le texte et rendre le tour.
nonisolated struct PooledLocalGenerator: AIGenerating {
    let model: any PoolableLocalModel
    let pool: MLXProviderPool
    /// La fenêtre (session de recherche) au nom de laquelle on attend.
    let requester: UUID
    /// `false` pour l'essai d'un modèle pas encore choisi (`MLXProviderPool.trialGenerator`) : il passe par
    /// la file mais n'est pas le modèle résident du pool.
    var requiresResidentModel = true

    private static func beginTurn(
        model: any PoolableLocalModel,
        pool: MLXProviderPool,
        requester: UUID,
        requiresResidentModel: Bool
    ) async throws -> LocalModelTurn {
        if requiresResidentModel {
            return try await pool.beginGeneration(with: model, requester: requester)
        }
        return try await pool.beginTrialGeneration(with: model, requester: requester)
    }

    /// Attente maximale de la vraie fin d'une génération avant de rendre le tour : la grâce de la barrière GPU (que
    /// MLX attend lui-même après un Stop), plus une marge pour que cette borne ne serve que de filet.
    static let innerEndLimit = LocalGPUWork.cancellationGrace + .milliseconds(500)

    func generate(prompt: String) async throws -> String {
        let turn = try await Self.beginTurn(
            model: model, pool: pool, requester: requester, requiresResidentModel: requiresResidentModel
        )
        let innerEnd = GenerationEndSignal()
        let result: Result<String, any Error>
        do {
            if let reporting = model as? any GenerationEndReporting {
                result = .success(try await reporting.generate(prompt: prompt, onFinish: { innerEnd.signal() }))
            } else {
                innerEnd.signal()
                result = .success(try await model.generate(prompt: prompt))
            }
        } catch {
            result = .failure(error)
        }
        // Après un Stop, l'appelant reprend la main tout de suite mais MLX peut finir son étape : voir le flux.
        await innerEnd.wait(atMost: Self.innerEndLimit)
        pool.endGeneration(turn)
        return try result.get()
    }

    /// Le tour est pris dans la tâche du flux, au premier besoin, et rendu quand la génération se
    /// termine — même si personne ne lit plus le flux : son abandon (`onTermination`) annule la
    /// tâche, donc la génération, donc l'attente.
    func streamGenerate(prompt: String) -> AsyncThrowingStream<String, Error> {
        let model = model
        let pool = pool
        let requester = requester
        let requiresResidentModel = requiresResidentModel
        return AsyncThrowingStream { continuation in
            let task = Task {
                let turn: LocalModelTurn
                do {
                    turn = try await Self.beginTurn(
                        model: model, pool: pool, requester: requester, requiresResidentModel: requiresResidentModel
                    )
                } catch {
                    continuation.finish(throwing: error)
                    return
                }
                let innerEnd = GenerationEndSignal()
                let stream: AsyncThrowingStream<String, Error>
                if let reporting = model as? any GenerationEndReporting {
                    stream = reporting.streamGenerate(prompt: prompt, onFinish: { innerEnd.signal() })
                } else {
                    // Aucun travail qui survive au flux : rien à attendre.
                    innerEnd.signal()
                    stream = model.streamGenerate(prompt: prompt)
                }
                do {
                    for try await snapshot in stream {
                        continuation.yield(snapshot)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
                // Après un Stop, le flux s'arrête tout de suite mais MLX peut finir son étape : le tour n'est rendu
                // qu'à la vraie fin, avec une borne (`innerEndLimit`) pour ne jamais bloquer la file.
                await innerEnd.wait(atMost: Self.innerEndLimit)
                pool.endGeneration(turn)
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Signal à un coup « la génération interne est vraiment finie », attendu avec une borne.
nonisolated final class GenerationEndSignal: Sendable {
    private struct State {
        var isDone = false
        var waiter: CheckedContinuation<Void, Never>?
    }

    private let state = Mutex(State())

    func signal() {
        let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
            state.isDone = true
            defer { state.waiter = nil }
            return state.waiter
        }
        waiter?.resume()
    }

    /// Rend la main au signal, ou après `limit`. Minuterie détachée : la tâche qui attend vient souvent d'être
    /// annulée (Stop), et son propre `Task.sleep` rendrait la main aussitôt.
    func wait(atMost limit: Duration) async {
        let timer = Task.detached { [self] in
            try? await Task.sleep(for: limit)
            signal()
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let isDone = state.withLock { state -> Bool in
                if !state.isDone { state.waiter = continuation }
                return state.isDone
            }
            if isDone { continuation.resume() }
        }
        timer.cancel()
    }
}
