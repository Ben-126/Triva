//
//  EraseScopeTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 (décision de Ben, 2026-11-26) : « Tout effacer » avec la synchronisation allumée efface PARTOUT.
//  Suppression objet par objet (qui se propage à iCloud et aux autres appareils), attente de l'export, et
//  SEULEMENT ENSUITE effacement du fichier local. Synchronisation éteinte : comportement inchangé.
//

import Testing
import Foundation
import SwiftData
@testable import Triva

@MainActor
private final class Journal {
    private(set) var lines: [String] = []
    func add(_ line: String) { lines.append(line) }
}

@MainActor
private struct LoggingDeleter: AllDeleting {
    let name: String
    let journal: Journal
    var failure: (any Error)?
    func deleteAll() throws {
        journal.add("supprime \(name)")
        if let failure { throw failure }
    }
}

private struct Boom: Error {}

@MainActor
private final class FakeWaiter: CloudExportWaiting {
    let journal: Journal
    var result: Bool
    private(set) var timeouts: [Duration] = []
    private(set) var startedAfter: [Date] = []

    init(journal: Journal, result: Bool) {
        self.journal = journal
        self.result = result
    }

    func waitForExport(startedAfter: Date, timeout: Duration) async -> Bool {
        journal.add("attend l'export")
        timeouts.append(timeout)
        self.startedAfter.append(startedAfter)
        return result
    }
}

/// Stockage qui sait se rouvrir (ouvreur en mémoire) dans le mode demandé ; l'effacement du fichier est journalisé.
@MainActor
private func makeStorage(mode: CloudSyncMode, journal: Journal) -> TrivaStorage {
    TrivaStorage(
        modeOpener: { _ in try TrivaModelContainer.makeInMemory() },
        initialMode: mode,
        retryDelaysMilliseconds: [],
        pause: { _ in },
        dataDeleter: { _ in journal.add("efface le fichier local") }
    )
}

@MainActor
private func makeEraser(
    storage: TrivaStorage,
    journal: Journal,
    waiter: FakeWaiter?,
    historyFailure: (any Error)? = nil
) -> LocalDataEraser {
    LocalDataEraser(
        chatHistory: LoggingDeleter(name: "historique", journal: journal, failure: historyFailure),
        favorites: LoggingDeleter(name: "favoris", journal: journal),
        discoverCache: DiscoverNoCache(),
        urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
        storage: storage,
        clearBrowserData: { .completed },
        exportWaiter: waiter,
        exportTimeout: .seconds(30)
    )
}

@MainActor
@Suite("Tout effacer : portée selon la synchronisation")
struct EraseScopeTests {
    private let cloud = CloudSyncMode.iCloud(containerID: "iCloud.test")

    @Test("Synchro éteinte : comportement inchangé, effacement du fichier d'un coup, aucune attente d'export")
    func syncOffIsUnchanged() async throws {
        let journal = Journal()
        let waiter = FakeWaiter(journal: journal, result: true)
        let eraser = makeEraser(storage: makeStorage(mode: .localOnly, journal: journal), journal: journal, waiter: waiter)
        try await eraser.eraseAll()
        #expect(journal.lines == ["efface le fichier local"])
        #expect(waiter.timeouts.isEmpty)
    }

    @Test("Synchro allumée : favoris puis historique objet par objet, attente de l'export (30 s), PUIS le fichier local")
    func syncOnErasesEverywhereInOrder() async throws {
        let journal = Journal()
        let waiter = FakeWaiter(journal: journal, result: true)
        let eraser = makeEraser(storage: makeStorage(mode: cloud, journal: journal), journal: journal, waiter: waiter)
        try await eraser.eraseAll()
        #expect(journal.lines == ["supprime favoris", "supprime historique", "attend l'export", "efface le fichier local"])
        #expect(waiter.timeouts == [.seconds(30)])
    }

    @Test("L'attente ne compte que les exports démarrés APRÈS les suppressions")
    func waitsForAnExportStartedAfterTheDeletions() async throws {
        let journal = Journal()
        let waiter = FakeWaiter(journal: journal, result: true)
        let before = Date.now
        let eraser = makeEraser(storage: makeStorage(mode: cloud, journal: journal), journal: journal, waiter: waiter)
        try await eraser.eraseAll()
        let started = try #require(waiter.startedAfter.first)
        #expect(started >= before)
    }

    @Test("Export non confirmé à temps : le fichier local n'est PAS effacé (sinon les suppressions ne partiraient jamais), étape iCloud en échec")
    func exportTimeoutKeepsTheLocalFile() async {
        let journal = Journal()
        let waiter = FakeWaiter(journal: journal, result: false)
        let eraser = makeEraser(storage: makeStorage(mode: cloud, journal: journal), journal: journal, waiter: waiter)
        do {
            try await eraser.eraseAll()
            Issue.record("eraseAll aurait dû lever incomplete")
        } catch {
            #expect(error == .incomplete(failedSteps: [.iCloud]))
        }
        #expect(journal.lines == ["supprime favoris", "supprime historique", "attend l'export"])
    }

    @Test("Une suppression en base qui échoue : on n'attend pas iCloud et on n'efface pas le fichier ; l'échec est dit")
    func failedDeletionSkipsTheWait() async {
        let journal = Journal()
        let waiter = FakeWaiter(journal: journal, result: true)
        let eraser = makeEraser(storage: makeStorage(mode: cloud, journal: journal), journal: journal, waiter: waiter, historyFailure: Boom())
        do {
            try await eraser.eraseAll()
            Issue.record("eraseAll aurait dû lever incomplete")
        } catch {
            #expect(error == .incomplete(failedSteps: [.history]))
        }
        #expect(journal.lines == ["supprime favoris", "supprime historique"])
    }

    @Test("Synchro allumée sans témoin d'export disponible : on ne prétend pas avoir effacé partout")
    func noWaiterMeansIncomplete() async {
        let journal = Journal()
        let eraser = makeEraser(storage: makeStorage(mode: cloud, journal: journal), journal: journal, waiter: nil)
        do {
            try await eraser.eraseAll()
            Issue.record("eraseAll aurait dû lever incomplete")
        } catch {
            #expect(error == .incomplete(failedSteps: [.iCloud]))
        }
        #expect(journal.lines == ["supprime favoris", "supprime historique"])
    }

    @Test("Le message d'échec nomme iCloud")
    func incompleteMessageMentionsICloud() {
        let message = LocalDataEraseSection.incompleteMessage(failedSteps: [.iCloud])
        #expect(message.contains("iCloud"))
    }
}
