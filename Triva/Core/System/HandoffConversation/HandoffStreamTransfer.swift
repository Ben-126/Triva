//
//  HandoffStreamTransfer.swift
//  Triva
//
//  Chantier 2.3 (mission H2, revu par la mission HF le 01/12) : le dialogue sur les flux de continuation, ouvert par le receveur.
//
//    receveur  --> « TRVQ » + version                      (5 octets : la requête)
//    envoyeur  --> « TRVH » + version + longueur + contenu (la discussion codée, `HandoffSnapshotCodec`)
//
//  La doc d'Apple décrit « une requête de l'app qui continue et une réponse de l'app d'origine ». Le receveur ouvre et
//  ferme tout ; l'envoyeur refuse une requête illisible sans rien répondre. La longueur annoncée est contrôlée AVANT de lire
//  le contenu.
//
//  HF : les flux passent par `HandoffStreamChannel` (programmés sur un run loop, jamais d'appel bloquant) et chaque phase par
//  `HandoffDeadline.race` (le délai rend la main à l'heure, même si un flux ne répond plus). Les trames ne changent pas.
//

import Foundation
import os

nonisolated enum HandoffStreamTransfer {
    /// Version du protocole de trame (octet qui suit la signature).
    static let protocolVersion: UInt8 = 1
    /// Délai d'une phase (requête, ou réponse). Le receveur a en plus un délai dur sur l'ensemble (`HandoffReceiver.hardDeadline`).
    static let defaultTimeout: Duration = .seconds(8)

    private static let requestMagic = Array("TRVQ".utf8)
    private static let responseMagic = Array("TRVH".utf8)
    private static let requestLength = 5
    private static let responseHeaderLength = 9

    // MARK: Trames

    /// Signature + version + longueur (4 octets, grand-boutiste) + contenu.
    static func frame(for payload: Data) -> Data {
        var frame = Data(responseMagic)
        frame.append(protocolVersion)
        var length = UInt32(clamping: payload.count).bigEndian
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(payload)
        return frame
    }

    private static func requestFrame() -> Data {
        Data(requestMagic + [protocolVersion])
    }

    // MARK: Receveur

    /// Demande la discussion à l'appareil d'origine.
    /// - Throws: `HandoffTransferError` (délai, coupure, trame refusée, contenu refusé), jamais un contenu partiel.
    @concurrent
    static func fetchSnapshot(
        over streams: HandoffStreamPair,
        expectedID: UUID,
        timeout: Duration = defaultTimeout,
        maxPayload: Int = HandoffSnapshotCodec.maxPayloadBytes
    ) async throws -> HandoffConversationSnapshot {
        let channel = HandoffStreamChannel(pair: streams, role: .receiver)
        channel.start()
        defer { channel.close() }
        let started = ContinuousClock.now
        let data = try await HandoffDeadline.race(timeout: timeout) {
            try await channel.write(requestFrame())
            HandoffLog.logger.info("Receveur : requête envoyée en \(HandoffLog.milliseconds(since: started), privacy: .public) ms")
            let header = try await channel.read(exactly: responseHeaderLength)
            guard Array(header.prefix(4)) == responseMagic, header[header.startIndex + 4] == protocolVersion else {
                throw HandoffTransferError.badFrame
            }
            let length = header.suffix(4).reduce(0) { ($0 << 8) | Int($1) }
            guard length <= maxPayload else { throw HandoffTransferError.tooLarge }
            HandoffLog.logger.info("Receveur : en-tête reçu, \(length, privacy: .public) octets annoncés")
            return try await channel.read(exactly: length)
        }
        HandoffLog.logger.notice("Receveur : \(data.count, privacy: .public) octets reçus en \(HandoffLog.milliseconds(since: started), privacy: .public) ms")
        do {
            return try HandoffSnapshotCodec.decode(data, expectedConversationID: expectedID, maxBytes: maxPayload)
        } catch let error as HandoffSnapshotError {
            throw HandoffTransferError.invalidSnapshot(error)
        }
    }

    // MARK: Envoyeur

    /// Répond à la requête de l'appareil qui continue. `payload` est lu sur le main actor, AU MOMENT de répondre : `nil`
    /// (réglage éteint depuis, conversation supprimée) ferme les flux sans rien envoyer.
    static func serve(
        over streams: HandoffStreamPair,
        timeout: Duration = defaultTimeout,
        payload: @escaping @MainActor @Sendable () -> Data?
    ) async throws {
        let channel = HandoffStreamChannel(pair: streams, role: .originator)
        channel.start()
        defer { channel.close() }
        let request = try await HandoffDeadline.race(timeout: timeout) {
            try await channel.read(exactly: requestLength)
        }
        guard Array(request.prefix(4)) == requestMagic, request[request.startIndex + 4] == protocolVersion else {
            HandoffLog.logger.error("Envoyeur : requête illisible, rien n'est servi")
            throw HandoffTransferError.badFrame
        }
        guard let data = await MainActor.run(body: payload), data.count <= HandoffSnapshotCodec.maxPayloadBytes else {
            HandoffLog.logger.notice("Envoyeur : rien à servir (réglage éteint, conversation absente ou trop lourde), flux fermés")
            return
        }
        let frame = frame(for: data)
        try await HandoffDeadline.race(timeout: timeout) {
            try await channel.write(frame)
        }
        HandoffLog.logger.notice("Envoyeur : \(data.count, privacy: .public) octets servis")
        // C'est le receveur qui ferme : attendre sa fin de flux (bref) plutôt que couper pendant que les derniers octets passent.
        _ = try? await HandoffDeadline.race(timeout: lingerTimeout) { try await channel.read(exactly: 1) }
    }

    /// Attente de la fermeture par le receveur, après l'envoi.
    static let lingerTimeout: Duration = .seconds(2)
}
