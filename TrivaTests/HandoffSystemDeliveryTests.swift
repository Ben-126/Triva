//
//  HandoffSystemDeliveryTests.swift
//  TrivaTests
//
//  Handoff (31/12) : une activité remise par le SYSTÈME (délégué de l'app sur Mac, délégué de scène sur iPhone et iPad)
//  arrive-t-elle jusqu'à `HandoffInbound` ? L'app est l'hôte des tests : c'est le vrai chemin, avec la vraie fenêtre.
//  L'activité porte une version inconnue : elle est comptée puis refusée, rien n'est écrit ni affiché.
//

import Foundation
import Testing
@testable import Triva
#if os(macOS)
import AppKit
import CoreSpotlight
#else
import UIKit
#endif

@MainActor
@Suite("Handoff : livraison par le système", .serialized)
struct HandoffSystemDeliveryTests {
    private static let unknownVersion = 99

    private func refusedActivity() -> NSUserActivity {
        let activity = NSUserActivity(activityType: HandoffPayload.activityType)
        activity.userInfo = [HandoffPayload.Key.version: Self.unknownVersion, HandoffPayload.Key.draft: "essai"]
        return activity
    }

    /// Attend qu'une condition devienne vraie, 5 s au plus.
    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test("App ouverte : l'activité remise au délégué du système arrive au receveur")
    func activityReachesInbound() async throws {
        let before = HandoffInbound.shared.receivedCount
        #if os(macOS)
        let delegate = try #require(NSApp.delegate)
        _ = delegate.application?(NSApp, continue: refusedActivity(), restorationHandler: { _ in })
        #else
        try await wait { UIApplication.shared.connectedScenes.contains { $0.activationState == .foregroundActive } }
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive })
        scene.delegate?.scene?(scene, continue: refusedActivity())
        #endif
        try await wait { HandoffInbound.shared.receivedCount > before }
        #expect(HandoffInbound.shared.receivedCount > before)
    }
}

#if os(macOS)
@MainActor
@Suite("Handoff : relais du délégué Mac")
struct HandoffMacDelegateRelayTests {
    private func makeDelegate(_ inbound: HandoffInbound) -> TrivaMacAppDelegate {
        TrivaMacAppDelegate(launcher: ExternalSearchLauncher(), attachmentVaultRoot: nil, handoff: inbound)
    }

    private func boundInbound() throws -> HandoffInbound {
        let inbound = HandoffInbound()
        inbound.bind(store: ChatHistoryStore(storage: TrivaStorage(container: try TrivaModelContainer.makeInMemory())))
        return inbound
    }

    private func activity(type: String) -> NSUserActivity {
        let activity = NSUserActivity(activityType: type)
        activity.userInfo = [HandoffPayload.Key.version: 99, HandoffPayload.Key.draft: "essai"]
        return activity
    }

    @Test("Une activité Handoff est prise et remise au receveur")
    func handoffActivityIsRelayed() throws {
        let inbound = try boundInbound()
        let handled = makeDelegate(inbound).application(NSApp, continue: activity(type: HandoffPayload.activityType)) { _ in }
        #expect(handled)
        #expect(inbound.receivedCount == 1)
    }

    @Test("Une activité d'un autre type est laissée au système")
    func otherActivityIsLeftAlone() throws {
        let inbound = try boundInbound()
        let handled = makeDelegate(inbound).application(NSApp, continue: activity(type: "com.example.autre")) { _ in }
        #expect(!handled)
        #expect(inbound.receivedCount == 0)
    }

    @Test("Résultat Spotlight touché : la conversation est ouverte ; un identifiant illisible est refusé")
    func spotlightResultIsRelayed() {
        var routes: [SystemRoute] = []
        let delegate = TrivaMacAppDelegate(
            launcher: ExternalSearchLauncher(), attachmentVaultRoot: nil, handoff: HandoffInbound(), submitRoute: { routes.append($0) }
        )
        let id = UUID()
        let touched = NSUserActivity(activityType: CSSearchableItemActionType)
        touched.userInfo = [CSSearchableItemActivityIdentifier: id.uuidString]
        #expect(delegate.application(NSApp, continue: touched) { _ in })
        #expect(routes == [.conversation(id)])

        touched.userInfo = [CSSearchableItemActivityIdentifier: "https://example.com"]
        #expect(!delegate.application(NSApp, continue: touched) { _ in })
        #expect(routes.count == 1)
    }

    @Test("Historique non branché : l'activité est refusée, sans plantage")
    func unboundInboundRefuses() {
        let inbound = HandoffInbound()
        let handled = makeDelegate(inbound).application(NSApp, continue: activity(type: HandoffPayload.activityType)) { _ in }
        #expect(!handled)
        #expect(inbound.receivedCount == 0)
    }
}
#endif
