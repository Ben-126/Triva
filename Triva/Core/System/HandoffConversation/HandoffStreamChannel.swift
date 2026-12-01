//
//  HandoffStreamChannel.swift
//  Triva
//
//  Mission HF (01/12) : lire et écrire sur les flux de continuation SANS jamais bloquer un fil.
//
//  Essai réel de Ben : Xcode signalait « Hang Risk », un fil `userInitiated` bloqué dans `_CFStreamOpen` en attendant un fil
//  de priorité plus basse. L'ancien code ouvrait et lisait les flux en mode « polling » (appels bloquants, aucun run loop).
//  La doc de `Stream.schedule(in:forMode:)` le dit : sans scrutation, le client programme le flux sur un run loop qui tourne,
//  et le délégué (`StreamDelegate.stream(_:handle:)`) reçoit les événements sur ce fil. C'est ce que fait ce canal :
//    - un fil à lui, priorité `utility` (rien d'urgent, et jamais une inversion de priorité contre un fil système) ;
//    - les deux flux programmés sur SON run loop AVANT `open()`, lus et écrits seulement quand ils l'annoncent
//      (`hasBytesAvailable`, `hasSpaceAvailable`), donc sans jamais attendre ;
//    - les attentes de l'appelant sont des continuations, reprises sous verrou : l'annulation et la fermeture les reprennent
//      tout de suite, SANS passer par le fil des flux (qui pourrait être coincé dans un appel système).
//  Une lecture ne prend jamais plus que ce qui est demandé : un envoyeur bavard ne remplit pas la mémoire.
//

import Foundation
import os

nonisolated final class HandoffStreamChannel: NSObject, StreamDelegate, @unchecked Sendable {
    /// Côté de la connexion, pour le journal seulement.
    enum Role: String, Sendable { case receiver, originator }

    private static let chunkSize = 64 * 1_024

    private let pair: HandoffStreamPair
    private let role: Role
    private let started = ContinuousClock.now
    private let lock = NSLock()
    private var thread: Thread?

    // Sous `lock`.
    private var pendingRead: ReadRequest?
    private var pendingWrite: WriteRequest?
    private var failure: HandoffTransferError?
    private var finished = false
    private var inputEnded = false

    init(pair: HandoffStreamPair, role: Role) {
        self.pair = pair
        self.role = role
        super.init()
    }

    // MARK: API de l'appelant

    /// Lance le fil des flux : il les programme sur son run loop, puis les ouvre. Ne bloque jamais l'appelant.
    func start() {
        let thread = Thread { [self] in runLoopMain() }
        thread.name = "Triva.Handoff.\(role.rawValue)"
        thread.qualityOfService = .utility
        lock.withLock { self.thread = thread }
        thread.start()
    }

    /// Lit exactement `count` octets. - Throws: `closedEarly` (fin ou erreur du flux), `cancelled`.
    func read(exactly count: Int) async throws -> Data {
        guard count > 0 else { return Data() }
        let request = ReadRequest(count: count)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                request.continuation = continuation
                if let error = enqueue(read: request) { continuation.resume(throwing: error); return }
                wake()
            }
        } onCancel: {
            fail(.cancelled)
        }
    }

    /// Écrit tout `data`. - Throws: `closedEarly`, `cancelled`.
    func write(_ data: Data) async throws {
        guard !data.isEmpty else { return }
        let request = WriteRequest(data: data)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                request.continuation = continuation
                if let error = enqueue(write: request) { continuation.resume(throwing: error); return }
                wake()
            }
        } onCancel: {
            fail(.cancelled)
        }
    }

    /// Ferme le canal. Ne bloque jamais : les attentes en cours échouent tout de suite, les flux sont fermés par leur fil.
    func close() {
        let shouldWake = lock.withLock {
            guard !finished else { return false }
            finished = true
            return true
        }
        guard shouldWake else { return }
        fail(.closedEarly)
        wake()
    }

    // MARK: File d'attente (sous verrou)

    private func enqueue(read request: ReadRequest) -> HandoffTransferError? {
        lock.withLock {
            if let failure { return failure }
            if finished { return .closedEarly }
            pendingRead = request
            return nil
        }
    }

    private func enqueue(write request: WriteRequest) -> HandoffTransferError? {
        lock.withLock {
            if let failure { return failure }
            if finished { return .closedEarly }
            pendingWrite = request
            return nil
        }
    }

    /// Échec définitif : les attentes en cours sont reprises ICI, sur le fil de l'appelant (jamais via le fil des flux).
    private func fail(_ error: HandoffTransferError) {
        let (read, write) = lock.withLock { () -> (ReadRequest?, WriteRequest?) in
            if failure == nil { failure = error }
            defer { pendingRead = nil; pendingWrite = nil }
            return (pendingRead, pendingWrite)
        }
        read?.continuation?.resume(throwing: error)
        write?.continuation?.resume(throwing: error)
    }

    /// Demande au fil des flux de faire avancer lectures et écritures (ou de se terminer).
    private func wake() {
        guard let thread = lock.withLock({ thread }) else { return }
        perform(#selector(pump), on: thread, with: nil, waitUntilDone: false)
    }

    // MARK: Fil des flux

    private func runLoopMain() {
        let runLoop = RunLoop.current
        for stream in [pair.input as Stream, pair.output as Stream] {
            stream.delegate = self
            stream.schedule(in: runLoop, forMode: .default)
        }
        HandoffLog.logger.info("Flux \(self.role.rawValue, privacy: .public) : ouverture (programmés sur un run loop)")
        pair.input.open()
        pair.output.open()
        while !lock.withLock({ finished }) {
            _ = runLoop.run(mode: .default, before: Date(timeIntervalSinceNow: 0.5))
        }
        for stream in [pair.input as Stream, pair.output as Stream] {
            stream.close()
            stream.remove(from: runLoop, forMode: .default)
            stream.delegate = nil
        }
        HandoffLog.logger.info("Flux \(self.role.rawValue, privacy: .public) : fermés après \(HandoffLog.milliseconds(since: self.started), privacy: .public) ms")
    }

    @objc private func pump() {
        guard !lock.withLock({ finished }) else { return }
        progressWrite()
        progressRead()
    }

    func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
        let side = aStream === pair.input ? "entrée" : "sortie"
        if eventCode.contains(.openCompleted) {
            HandoffLog.logger.info("Flux \(self.role.rawValue, privacy: .public) : \(side, privacy: .public) ouverte en \(HandoffLog.milliseconds(since: self.started), privacy: .public) ms")
        }
        if eventCode.contains(.errorOccurred) {
            let description = aStream.streamError.map(HandoffLog.describe) ?? "inconnue"
            HandoffLog.logger.error("Flux \(self.role.rawValue, privacy: .public) : erreur sur \(side, privacy: .public) (\(description, privacy: .public))")
            fail(.closedEarly)
            return
        }
        if eventCode.contains(.endEncountered) {
            if aStream === pair.input {
                lock.withLock { inputEnded = true }
            } else {
                fail(.closedEarly)
                return
            }
        }
        pump()
    }

    /// Écrit ce que la sortie accepte sans attendre.
    private func progressWrite() {
        guard let request = lock.withLock({ pendingWrite }) else { return }
        while request.offset < request.data.count, pair.output.hasSpaceAvailable {
            let length = min(Self.chunkSize, request.data.count - request.offset)
            let written = request.data.withUnsafeBytes { raw -> Int in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                return pair.output.write(base + request.offset, maxLength: length)
            }
            guard written > 0 else { fail(.closedEarly); return }
            request.offset += written
        }
        guard request.offset >= request.data.count else { return }
        let finishedRequest = lock.withLock { () -> WriteRequest? in
            guard pendingWrite === request else { return nil }
            pendingWrite = nil
            return request
        }
        finishedRequest?.continuation?.resume()
    }

    /// Lit ce que l'entrée a déjà, jamais plus que demandé.
    private func progressRead() {
        guard let request = lock.withLock({ pendingRead }) else { return }
        var buffer = [UInt8](repeating: 0, count: Self.chunkSize)
        while request.buffer.count < request.count, pair.input.hasBytesAvailable {
            let wanted = min(Self.chunkSize, request.count - request.buffer.count)
            let read = pair.input.read(&buffer, maxLength: wanted)
            if read > 0 {
                request.buffer.append(contentsOf: buffer.prefix(read))
            } else if read == 0 {
                lock.withLock { inputEnded = true }
                break
            } else {
                fail(.closedEarly)
                return
            }
        }
        if request.buffer.count >= request.count {
            let finishedRequest = lock.withLock { () -> ReadRequest? in
                guard pendingRead === request else { return nil }
                pendingRead = nil
                return request
            }
            finishedRequest?.continuation?.resume(returning: request.buffer)
        } else if lock.withLock({ inputEnded }) {
            fail(.closedEarly)
        }
    }

    // MARK: Requêtes

    private final class ReadRequest: @unchecked Sendable {
        let count: Int
        var buffer = Data()
        var continuation: CheckedContinuation<Data, any Error>?
        init(count: Int) { self.count = count }
    }

    private final class WriteRequest: @unchecked Sendable {
        let data: Data
        var offset = 0
        var continuation: CheckedContinuation<Void, any Error>?
        init(data: Data) { self.data = data }
    }
}
