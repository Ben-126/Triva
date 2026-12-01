//
//  CloudSyncEventTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 : suivi de la synchronisation (événements du conteneur CloudKit, changements distants).
//  Aucun test ne crée de CKContainer ni d'événement réel : on injecte des événements déjà décodés et des
//  notifications sur un centre privé.
//

import Testing
import Foundation
@testable import Triva

@MainActor
@Suite("CloudSyncEventMonitor : événements et attente d'export")
struct CloudSyncEventMonitorTests {
    private func event(
        _ kind: CloudSyncEvent.Kind,
        start: TimeInterval,
        end: TimeInterval? = nil,
        succeeded: Bool = true,
        error: String? = nil
    ) -> CloudSyncEvent {
        CloudSyncEvent(
            kind: kind,
            startDate: Date(timeIntervalSince1970: start),
            endDate: end.map { Date(timeIntervalSince1970: $0) },
            succeeded: succeeded,
            errorDescription: error
        )
    }

    @Test("Aucun événement : aucune date de synchronisation, aucune erreur, pas en cours")
    func startsEmpty() {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        #expect(monitor.lastSuccessfulSyncDate == nil)
        #expect(monitor.lastErrorDescription == nil)
        #expect(monitor.isSyncing == false)
    }

    @Test("Un événement en cours (pas de date de fin) : synchronisation en cours")
    func runningEvent() {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        monitor.record(event(.export, start: 10))
        #expect(monitor.isSyncing)
    }

    @Test("Import ou export réussi : date de dernière synchro ; un échec garde le message, la synchro réussie l'efface")
    func successAndFailure() {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        monitor.record(event(.import, start: 10, end: 12))
        #expect(monitor.lastSuccessfulSyncDate == Date(timeIntervalSince1970: 12))
        monitor.record(event(.export, start: 20, end: 21, succeeded: false, error: "quota"))
        #expect(monitor.lastErrorDescription == "quota")
        #expect(monitor.lastSuccessfulSyncDate == Date(timeIntervalSince1970: 12))
        monitor.record(event(.export, start: 30, end: 31))
        #expect(monitor.lastErrorDescription == nil)
        #expect(monitor.lastSuccessfulSyncDate == Date(timeIntervalSince1970: 31))
    }

    @Test("L'installation (setup) ne compte pas comme une synchronisation")
    func setupIsNotASync() {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        monitor.record(event(.setup, start: 1, end: 2))
        #expect(monitor.lastSuccessfulSyncDate == nil)
    }

    @Test("Un import réussi déclenche le crochet de changement distant ; un export ou un échec, non")
    func importHook() {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        var calls = 0
        monitor.onImportSucceeded = { calls += 1 }
        monitor.record(event(.export, start: 1, end: 2))
        monitor.record(event(.import, start: 3, end: 4, succeeded: false, error: "x"))
        #expect(calls == 0)
        monitor.record(event(.import, start: 5, end: 6))
        #expect(calls == 1)
    }

    @Test("waitForExport : vrai dès qu'un export démarré après l'instant donné se termine avec succès")
    func waitSucceeds() async {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        let since = Date(timeIntervalSince1970: 100)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            monitor.record(event(.export, start: 101, end: 102))
        }
        #expect(await monitor.waitForExport(startedAfter: since, timeout: .seconds(5)))
    }

    @Test("waitForExport : un export démarré AVANT l'instant, un export raté ou un import ne comptent pas ; délai dépassé = faux")
    func waitIgnoresOtherEvents() async {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        let since = Date(timeIntervalSince1970: 100)
        monitor.record(event(.export, start: 90, end: 99))
        monitor.record(event(.export, start: 101, end: 102, succeeded: false, error: "x"))
        monitor.record(event(.import, start: 101, end: 102))
        monitor.record(event(.export, start: 105))
        #expect(await monitor.waitForExport(startedAfter: since, timeout: .milliseconds(200)) == false)
    }

    @Test("waitForExport : un export déjà terminé avec succès après l'instant est vu tout de suite")
    func waitSeesPastEvent() async {
        let monitor = CloudSyncEventMonitor(center: NotificationCenter())
        monitor.record(event(.export, start: 101, end: 102))
        #expect(await monitor.waitForExport(startedAfter: Date(timeIntervalSince1970: 100), timeout: .milliseconds(100)))
    }
}

@MainActor
@Suite("RemoteChangeObserver")
struct RemoteChangeObserverTests {
    @Test("Une notification du bon nom appelle le crochet ; une autre, non ; après arrêt, plus rien")
    func observes() async throws {
        let center = NotificationCenter()
        let name = Notification.Name("triva.test.remote-change")
        var calls = 0
        let observer = RemoteChangeObserver(name: name, center: center) { calls += 1 }
        center.post(name: name, object: nil)
        center.post(name: Notification.Name("autre"), object: nil)
        try await waitUntil { calls == 1 }
        #expect(calls == 1)
        observer.stop()
        center.post(name: name, object: nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls == 1)
    }

    @Test("Le nom réel est celui de Core Data pour les changements de magasin")
    func realName() {
        #expect(RemoteChangeObserver.storeRemoteChangeName.rawValue == "NSPersistentStoreRemoteChangeNotification")
    }
}

/// Attente coopérative (Task.sleep, jamais Task.yield seul).
@MainActor
private func waitUntil(timeout: Duration = .seconds(3), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
}
