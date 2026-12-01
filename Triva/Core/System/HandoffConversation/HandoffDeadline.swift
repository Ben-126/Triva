//
//  HandoffDeadline.swift
//  Triva
//
//  Mission HF (01/12) : un délai qui tient TOUJOURS. Sur le Mac de Ben, une ouverture de flux bloquée (`_CFStreamOpen`)
//  empêchait le repli d'arriver : l'ancien délai fermait d'abord les flux, et cette fermeture attendait l'ouverture bloquée.
//
//  Ici, le résultat est rendu dès que l'opération finit OU que le délai expire, sans jamais attendre la fin de l'autre :
//  l'opération perdante est seulement annulée (si elle ignore l'annulation, elle finit plus tard, dans le vide).
//

import Foundation

nonisolated enum HandoffDeadline {
    /// Le premier arrivé : le résultat de `operation`, ou `HandoffTransferError.timedOut` au bout de `timeout`.
    /// - Throws: l'erreur de `operation`, `timedOut`, ou `cancelled` si l'appelant est annulé (tout de suite, lui aussi).
    static func race<T: Sendable>(
        timeout: Duration,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let gate = OneShot<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.install(continuation)
                let work = Task {
                    do { gate.finish(.success(try await operation())) } catch { gate.finish(.failure(error)) }
                }
                let timer = Task {
                    do { try await Task.sleep(for: timeout) } catch { return }
                    gate.finish(.failure(HandoffTransferError.timedOut))
                }
                gate.onFinish { work.cancel(); timer.cancel() }
            }
        } onCancel: {
            gate.finish(.failure(HandoffTransferError.cancelled))
        }
    }

    /// Un seul résultat, quel que soit l'ordre d'arrivée (opération, délai, annulation, même avant l'installation).
    private final class OneShot<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, any Error>?
        private var pending: Result<T, any Error>?
        private var done = false
        private var cleanup: (@Sendable () -> Void)?

        func install(_ continuation: CheckedContinuation<T, any Error>) {
            lock.lock()
            if let pending {
                done = true
                lock.unlock()
                continuation.resume(with: pending)
                return
            }
            self.continuation = continuation
            lock.unlock()
        }

        /// Ce qu'il faut annuler une fois le résultat connu (déjà connu : tout de suite).
        func onFinish(_ action: @escaping @Sendable () -> Void) {
            lock.lock()
            if done {
                lock.unlock()
                action()
                return
            }
            cleanup = action
            lock.unlock()
        }

        func finish(_ result: Result<T, any Error>) {
            lock.lock()
            guard !done else { lock.unlock(); return }
            guard let continuation else {
                if pending == nil { pending = result }
                lock.unlock()
                return
            }
            done = true
            self.continuation = nil
            let action = cleanup
            cleanup = nil
            lock.unlock()
            // La reprise d'abord : rien de ce qui suit ne peut la retarder.
            continuation.resume(with: result)
            action?()
        }
    }
}
