//
//  HandoffDeadlineTests.swift
//  TrivaTests
//
//  Mission HF (01/12, essais réels de Ben) : sur le Mac, le Handoff ne faisait RIEN, ni la discussion ni le texte. Une ouverture
//  de flux bloquée (`_CFStreamOpen`) empêchait le repli d'arriver : le délai attendait la fermeture des flux, qui attendait
//  elle-même l'ouverture. Ces tests verrouillent la règle : le délai rend la main à l'heure, quoi que fasse l'opération, et le
//  receveur se replie toujours sur le texte.
//

import Foundation
import Testing
@testable import Triva

/// Une attente qui IGNORE l'annulation : comme un appel système bloqué, elle ne finit qu'à son heure.
private func uncooperativeWait(_ seconds: Double) async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { continuation.resume() }
    }
}

/// Une source de flux qui ne livre jamais à temps (le système ne rappelle pas `getContinuationStreams`).
private struct SilentStreamSource: HandoffStreamSource {
    func streams() async throws -> HandoffStreamPair {
        await uncooperativeWait(3)
        throw HandoffTransferError.noStreams
    }
}

@MainActor
private final class StuckFetcher: HandoffConversationFetching {
    func fetch(expectedID: UUID) async throws -> HandoffConversationSnapshot {
        await uncooperativeWait(3)
        throw HandoffTransferError.closedEarly
    }
}

@MainActor
private final class NeverImporter: HandoffConversationImporting {
    private(set) var calls = 0
    func importHandoff(_ snapshot: HandoffConversationSnapshot, isHeldByAWindow: Bool) throws -> HandoffImportResult {
        calls += 1
        return HandoffImportResult(conversationID: snapshot.id, disposition: .created)
    }
}

@Suite("Handoff : délais qui tiennent toujours", .timeLimit(.minutes(1)))
struct HandoffDeadlineTests {
    @Test("Opération plus rapide que le délai : son résultat est rendu")
    func operationWins() async throws {
        let value = try await HandoffDeadline.race(timeout: .seconds(5)) { 42 }
        #expect(value == 42)
    }

    @Test("Opération qui ignore l'annulation : le délai rend quand même la main à l'heure")
    func deadlineWinsAgainstStuckOperation() async throws {
        let started = ContinuousClock.now
        await #expect(throws: HandoffTransferError.timedOut) {
            try await HandoffDeadline.race(timeout: .milliseconds(200)) {
                await uncooperativeWait(3)
                return 1
            }
        }
        #expect(ContinuousClock.now - started < .seconds(2))
    }

    @Test("L'erreur de l'opération passe telle quelle")
    func operationErrorPropagates() async throws {
        await #expect(throws: HandoffTransferError.badFrame) {
            try await HandoffDeadline.race(timeout: .seconds(5)) { () async throws -> Int in throw HandoffTransferError.badFrame }
        }
    }

    @Test("Appelant annulé : la course rend `cancelled` tout de suite, même si l'opération est bloquée")
    func callerCancellation() async throws {
        let task = Task {
            try await HandoffDeadline.race(timeout: .seconds(30)) {
                await uncooperativeWait(3)
                return 1
            }
        }
        try await Task.sleep(for: .milliseconds(100))
        let started = ContinuousClock.now
        task.cancel()
        await #expect(throws: HandoffTransferError.cancelled) { try await task.value }
        #expect(ContinuousClock.now - started < .seconds(2))
    }

    @Test("Le système ne livre pas les flux : le receveur abandonne au bout du délai des flux, pas jamais")
    @MainActor
    func silentStreamsTimeOut() async throws {
        let fetcher = HandoffStreamFetcher(source: SilentStreamSource(), timeout: .seconds(5), streamsTimeout: .milliseconds(200))
        let started = ContinuousClock.now
        await #expect(throws: HandoffTransferError.noStreams) {
            try await fetcher.fetch(expectedID: HandoffFixtures.conversationID)
        }
        #expect(ContinuousClock.now - started < .seconds(2))
    }

    @Test("Récupération bloquée : le receveur se replie sur le texte au délai dur, rien n'est enregistré")
    @MainActor
    func stuckFetchFallsBackOnTime() async throws {
        let payload = try #require(HandoffPayload(draft: "Ma question", conversationID: HandoffFixtures.conversationID, draftIsTyped: true))
        let importer = NeverImporter()
        let started = ContinuousClock.now
        let result = await HandoffReceiver.receive(
            payload: payload, fetcher: StuckFetcher(), importer: importer,
            isHeldByAWindow: { _ in false }, deadline: .milliseconds(250)
        )
        #expect(result == .fellBack(draft: "Ma question"))
        #expect(ContinuousClock.now - started < .seconds(2))
        #expect(importer.calls == 0)
        #expect(HandoffReceiver.routes(for: result) == [.draft("Ma question")])
    }

    @Test("Le délai dur du receveur reste court : un clic sur le Dock ne doit pas laisser l'utilisateur sans rien")
    func hardDeadlineIsShort() {
        #expect(HandoffReceiver.hardDeadline <= .seconds(10))
        #expect(HandoffStreamFetcher.defaultStreamsTimeout < HandoffReceiver.hardDeadline)
    }
}

@Suite("Handoff : annonce seulement au premier plan")
struct HandoffAdvertisingPhaseTests {
    @Test("Annoncé seulement avec un contenu ET une scène active")
    func advertisesOnlyWhenActive() {
        #expect(HandoffPlan.shouldAdvertise(hasPayload: true, isSceneActive: true))
        #expect(!HandoffPlan.shouldAdvertise(hasPayload: true, isSceneActive: false))
        #expect(!HandoffPlan.shouldAdvertise(hasPayload: false, isSceneActive: true))
        #expect(!HandoffPlan.shouldAdvertise(hasPayload: false, isSceneActive: false))
    }
}
