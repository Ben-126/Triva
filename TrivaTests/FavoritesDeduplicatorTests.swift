//
//  FavoritesDeduplicatorTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 : CloudKit n'impose pas l'unicité. Deux appareils qui mettent le même message en favori hors
//  ligne créent deux `StoredFavorite` avec le même `messageID` ; on garde le plus ancien.
//

import Testing
import Foundation
import SwiftData
@testable import Triva

@Suite("FavoritesDeduplicator : logique pure")
struct FavoritesDeduplicatorTests {
    private func entry(_ id: UInt8, message: UInt8, saved: TimeInterval) -> FavoritesDeduplicator.Entry {
        FavoritesDeduplicator.Entry(
            id: UUID(uuid: (id, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)),
            messageID: UUID(uuid: (message, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)),
            savedAt: Date(timeIntervalSince1970: saved)
        )
    }

    @Test("Aucun doublon : rien à supprimer")
    func noDuplicates() {
        let entries = [entry(1, message: 1, saved: 10), entry(2, message: 2, saved: 20)]
        #expect(FavoritesDeduplicator.duplicates(in: entries).isEmpty)
        #expect(FavoritesDeduplicator.duplicates(in: []).isEmpty)
    }

    @Test("Deux favoris du même message : on garde le plus ancien, on supprime l'autre")
    func keepsTheOldest() {
        let old = entry(1, message: 7, saved: 10)
        let recent = entry(2, message: 7, saved: 99)
        #expect(FavoritesDeduplicator.duplicates(in: [recent, old]) == [recent.id])
        #expect(FavoritesDeduplicator.duplicates(in: [old, recent]) == [recent.id])
    }

    @Test("Trois exemplaires, deux messages : un survivant par message")
    func threeCopies() {
        let a1 = entry(1, message: 1, saved: 30)
        let a2 = entry(2, message: 1, saved: 10)
        let a3 = entry(3, message: 1, saved: 20)
        let b = entry(4, message: 2, saved: 5)
        let removed = Set(FavoritesDeduplicator.duplicates(in: [a1, a2, a3, b]))
        #expect(removed == [a1.id, a3.id])
    }

    @Test("Même date : départage déterministe par identifiant, quel que soit l'ordre d'entrée")
    func deterministicTieBreak() {
        let first = entry(1, message: 3, saved: 50)
        let second = entry(2, message: 3, saved: 50)
        let forward = FavoritesDeduplicator.duplicates(in: [first, second])
        let backward = FavoritesDeduplicator.duplicates(in: [second, first])
        #expect(forward == backward)
        #expect(forward.count == 1)
    }
}

@MainActor
@Suite("FavoritesStore : retrait des doublons venus d'iCloud")
struct FavoritesStoreDeduplicationTests {
    private func makeStores() throws -> (history: ChatHistoryStore, favorites: FavoritesStore, container: ModelContainer) {
        let container = try TrivaModelContainer.makeInMemory()
        return (ChatHistoryStore(container: container), FavoritesStore(container: container), container)
    }

    @Test("Deux favoris du même message : un seul reste, le plus ancien, ses sources avec lui ; la révision change")
    func removesTheNewerCopy() throws {
        let (_, favorites, container) = try makeStores()
        let message = UUID()
        let context = container.mainContext
        let older = StoredFavorite(messageID: message, conversationID: nil, question: "Q", answer: "A", savedAt: Date(timeIntervalSince1970: 100))
        let newer = StoredFavorite(messageID: message, conversationID: nil, question: "Q", answer: "A", savedAt: Date(timeIntervalSince1970: 200))
        let other = StoredFavorite(messageID: UUID(), conversationID: nil, question: "Autre", answer: "B", savedAt: Date(timeIntervalSince1970: 150))
        for favorite in [older, newer, other] { context.insert(favorite) }
        try context.save()
        let revisionBefore = favorites.revision

        let removed = try favorites.removeDuplicates()

        #expect(removed == 1)
        let remaining = try favorites.favorites()
        #expect(remaining.count == 2)
        #expect(remaining.contains { $0.id == older.id })
        #expect(remaining.contains { $0.id == other.id })
        #expect(favorites.revision != revisionBefore)
    }

    @Test("Aucun doublon : aucune écriture, la révision ne bouge pas")
    func noWriteWhenClean() throws {
        let (history, favorites, _) = try makeStores()
        let conversation = try history.createConversation(title: "Sujet")
        let question = try history.appendUserMessage(to: conversation, text: "Question")
        let answer = try history.appendAssistantMessage(to: conversation, text: "Réponse", sources: [])
        _ = question
        _ = try favorites.mark(answer)
        let revisionBefore = favorites.revision
        #expect(try favorites.removeDuplicates() == 0)
        #expect(favorites.revision == revisionBefore)
    }
}
