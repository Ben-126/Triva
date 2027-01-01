//
//  HandoffReceiver.swift
//  Triva
//
//  Chantier 2.3 (mission H2) : ce que fait le receveur d'une activité Handoff.
//    - l'en-tête annonce une discussion : on la demande par les flux, on la vérifie, on l'enregistre (fusion ou nouvelle
//      conversation), puis on l'ouvre ; le texte tapé, s'il y en a un, va dans la barre de saisie ;
//    - le flux échoue (délai, coupure, refus, contenu refusé, base indisponible) : repli sur le texte de H1 (brouillon, ou
//      dernière question), et un message clair dit que la discussion n'est pas arrivée ;
//    - pas de discussion annoncée : le texte seul, comme H1.
//  Rien n'est jamais envoyé : le résultat ne se traduit qu'en routes qui naviguent ou remplissent la barre de saisie.
//

import Foundation
import os

/// Les flux de continuation, tels que le système les donne (ou non).
protocol HandoffStreamSource: Sendable {
    func streams() async throws -> HandoffStreamPair
}

@MainActor
protocol HandoffConversationFetching {
    func fetch(expectedID: UUID) async throws -> HandoffConversationSnapshot
}

@MainActor
protocol HandoffConversationImporting {
    func importHandoff(_ snapshot: HandoffConversationSnapshot, isHeldByAWindow: Bool) throws -> HandoffImportResult
}

/// Récupère la discussion par les flux d'une source (le système, ou des tuyaux factices dans les tests).
///
/// Mission HF : l'attente des flux est bornée (`streamsTimeout`) ; le système peut ne jamais rappeler.
struct HandoffStreamFetcher: HandoffConversationFetching {
    /// Le système rend d'ordinaire les flux en moins d'une seconde ; au-delà, l'autre appareil ne répondra pas.
    nonisolated static let defaultStreamsTimeout: Duration = .seconds(4)

    let source: any HandoffStreamSource
    let timeout: Duration
    let streamsTimeout: Duration

    init(
        source: any HandoffStreamSource,
        timeout: Duration = HandoffStreamTransfer.defaultTimeout,
        streamsTimeout: Duration = HandoffStreamFetcher.defaultStreamsTimeout
    ) {
        self.source = source
        self.timeout = timeout
        self.streamsTimeout = streamsTimeout
    }

    func fetch(expectedID: UUID) async throws -> HandoffConversationSnapshot {
        let source = source
        let streams: HandoffStreamPair
        do {
            streams = try await HandoffDeadline.race(timeout: streamsTimeout) { try await source.streams() }
        } catch HandoffTransferError.timedOut {
            HandoffLog.logger.error("Receveur : le système n'a pas livré les flux à temps")
            throw HandoffTransferError.noStreams
        }
        return try await HandoffStreamTransfer.fetchSnapshot(over: streams, expectedID: expectedID, timeout: timeout)
    }
}

nonisolated enum HandoffReceiveResult: Equatable, Sendable {
    /// Discussion enregistrée (sous cet identifiant) ; `draft` : le texte tapé à mettre dans la barre.
    case conversation(id: UUID, draft: String?)
    /// Aucune discussion annoncée : le texte seul (comportement de H1).
    case draft(String)
    /// La discussion n'est pas arrivée : le texte seul, et un message le dit.
    case fellBack(draft: String)
    /// Annulé (une autre activité est arrivée) : rien à faire.
    case cancelled
}

@MainActor
enum HandoffReceiver {
    /// Validé par Ben le 2027-01-01.
    static let fallbackNotice = String(localized: "La discussion n'a pas pu arriver depuis l'autre appareil. Seul le texte de ta question a été repris.", comment: "Bandeau d'information après un Handoff (continuité entre appareils) : la conversation n'a pas pu être transférée depuis l'autre appareil de l'utilisateur, seul le texte de sa question est repris. « discussion » = la conversation avec Triva. Deux phrases, tutoiement.")

    /// Délai DUR de toute la réception (flux, transfert, enregistrement) : au-delà, le texte seul est repris. Mission HF :
    /// l'essai réel n'affichait RIEN parce qu'aucun délai ne tenait quand un flux restait bloqué.
    nonisolated static let hardDeadline: Duration = .seconds(10)

    static func receive(
        payload: HandoffPayload,
        fetcher: (any HandoffConversationFetching)?,
        importer: any HandoffConversationImporting,
        isHeldByAWindow: @escaping (UUID) -> Bool,
        deadline: Duration = HandoffReceiver.hardDeadline
    ) async -> HandoffReceiveResult {
        guard let announcedID = payload.conversationID, let fetcher else { return .draft(payload.draft) }
        let attempt = Task { @MainActor in
            await receiveConversation(
                payload: payload, announcedID: announcedID, fetcher: fetcher, importer: importer, isHeldByAWindow: isHeldByAWindow
            )
        }
        do {
            return try await HandoffDeadline.race(timeout: deadline) { await attempt.value }
        } catch HandoffTransferError.timedOut {
            // L'essai continue peut-être (flux bloqué) : il est annulé, et rien ne sera enregistré après coup.
            attempt.cancel()
            HandoffLog.logger.error("Receveur : délai dur atteint, repli sur le texte")
            return .fellBack(draft: payload.draft)
        } catch {
            attempt.cancel()
            return .cancelled
        }
    }

    private static func receiveConversation(
        payload: HandoffPayload,
        announcedID: UUID,
        fetcher: any HandoffConversationFetching,
        importer: any HandoffConversationImporting,
        isHeldByAWindow: (UUID) -> Bool
    ) async -> HandoffReceiveResult {
        do {
            let snapshot = try await fetcher.fetch(expectedID: announcedID)
            guard snapshot.id == announcedID else { return .fellBack(draft: payload.draft) }
            // Délai dépassé pendant le transfert : la réception a déjà été rendue (repli), on n'enregistre plus rien.
            try Task.checkCancellation()
            let imported = try importer.importHandoff(snapshot, isHeldByAWindow: isHeldByAWindow(announcedID))
            return .conversation(id: imported.conversationID, draft: payload.draftIsTyped ? payload.draft : nil)
        } catch is CancellationError {
            return .cancelled
        } catch HandoffTransferError.cancelled {
            return .cancelled
        } catch {
            HandoffLog.logger.error("Receveur : la discussion n'est pas arrivée (\(HandoffLog.describe(error), privacy: .public)), repli sur le texte")
            return .fellBack(draft: payload.draft)
        }
    }

    /// Les routes à appliquer : ouvrir la conversation, puis remplir la barre. Jamais un envoi.
    static func routes(for result: HandoffReceiveResult) -> [SystemRoute] {
        switch result {
        case .conversation(let id, let draft):
            [SystemRoute.conversation(id)] + (draft.map { [SystemRoute.draft($0)] } ?? [])
        case .draft(let text), .fellBack(let text):
            [.draft(text)]
        case .cancelled:
            []
        }
    }

    /// Mac : ouvrir une conversation dans une NOUVELLE fenêtre ne peut pas y déposer le texte tapé (le lanceur de fenêtres
    /// ouvrirait une seconde fenêtre pour le texte). La conversation passe, le texte tapé est laissé de côté.
    static func routesForNewWindow(_ routes: [SystemRoute]) -> [SystemRoute] {
        let hasConversation = routes.contains { if case .conversation = $0 { true } else { false } }
        guard hasConversation else { return routes }
        return routes.filter { if case .draft = $0 { false } else { true } }
    }
}
