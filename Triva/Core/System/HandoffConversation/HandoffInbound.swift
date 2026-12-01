//
//  HandoffInbound.swift
//  Triva
//
//  Chantier 2.3 (mission H2) : le point d'entrée d'une activité Handoff reçue (appelé par `continuesHandoff`).
//  Entrée EXTERNE. Il lit l'en-tête (version, texte, identifiant), demande la discussion par les flux quand elle est
//  annoncée, puis pose le résultat : Mac = fenêtre au premier plan si elle est vide, sinon nouvelle fenêtre ; iPhone et
//  iPad = la file des routes du système. Rien n'est jamais envoyé.
//

import Foundation
import os

@MainActor
final class HandoffInbound {
    static let shared = HandoffInbound()

    /// Attente avant d'afficher le message de repli : le temps que la route (texte, fenêtre neuve) soit posée.
    static let noticeDelay: Duration = .milliseconds(300)

    private var duplicateGuard = HandoffDuplicateGuard(window: 3)
    private var currentTask: Task<Void, Never>?

    init() {}

    func receive(_ activity: NSUserActivity, store: ChatHistoryStore) {
        HandoffLog.logger.notice("Receveur : activité reçue (type reconnu=\(activity.activityType == HandoffPayload.activityType, privacy: .public), \(activity.userInfo?.count ?? 0, privacy: .public) clés)")
        guard let payload = HandoffRoute.payload(forActivityType: activity.activityType, userInfo: activity.userInfo) else {
            HandoffLog.logger.error("Receveur : en-tête refusé (version, type ou texte illisible)")
            return
        }
        guard duplicateGuard.shouldHandle(key: "\(payload.conversationID?.uuidString ?? "-")|\(payload.draft)", now: Date()) else {
            HandoffLog.logger.info("Receveur : même activité reçue deux fois, la seconde est ignorée")
            return
        }
        HandoffLog.logger.notice("Receveur : en-tête lu (discussion annoncée=\(payload.conversationID != nil, privacy: .public), texte tapé=\(payload.draftIsTyped, privacy: .public), \(payload.draft.count, privacy: .public) caractères)")
        // Les flux se demandent ICI, de façon synchrone, avant tout `await` (voir `HandoffActivityStreams`).
        let fetcher = payload.conversationID == nil
            ? nil
            : HandoffStreamFetcher(source: HandoffActivityStreams(activity: activity))
        currentTask?.cancel()
        currentTask = Task { [weak self] in
            let result = await HandoffReceiver.receive(
                payload: payload,
                fetcher: fetcher,
                importer: store,
                isHeldByAWindow: { WindowConversationRegistry.shared.isHeld($0, excluding: UUID()) }
            )
            await self?.place(result)
        }
    }

    private func place(_ result: HandoffReceiveResult) async {
        let routes = HandoffReceiver.routes(for: result)
        HandoffLog.logger.notice("Receveur : résultat \(Self.describe(result), privacy: .public), \(routes.count, privacy: .public) route(s)")
        guard !routes.isEmpty else { return }
        #if os(macOS)
        if HandoffWindowPlacement.shared.placeInForegroundEmptyWindow(routes) {
            HandoffLog.logger.notice("Receveur Mac : posé dans la fenêtre au premier plan (vide)")
        } else {
            HandoffLog.logger.notice("Receveur Mac : aucune fenêtre au premier plan vide, nouvelle fenêtre demandée")
            HandoffReceiver.routesForNewWindow(routes).forEach { SystemRouteCenter.shared.submit($0) }
        }
        #else
        routes.forEach { SystemRouteCenter.shared.submit($0) }
        HandoffLog.logger.notice("Receveur : routes déposées dans la file du système")
        #endif
        if case .fellBack = result {
            try? await Task.sleep(for: Self.noticeDelay)
            HandoffNoticeCenter.shared.post(HandoffReceiver.fallbackNotice)
        }
    }

    /// Le cas du résultat, sans son texte.
    private static func describe(_ result: HandoffReceiveResult) -> String {
        switch result {
        case .conversation(_, let draft): draft == nil ? "conversation" : "conversation+texte"
        case .draft: "texte seul"
        case .fellBack: "repli sur le texte"
        case .cancelled: "annulé"
        }
    }
}
