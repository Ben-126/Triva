//
//  EraseOrphansTests.swift
//  TrivaTests
//
//  Revue W11-RK (chantier 2.3) : « Tout effacer » ne doit laisser AUCUN objet derrière lui, même un objet orphelin.
//
//  Avec la synchronisation iCloud, CloudKit livre les relations dans le désordre : un message peut arriver avant sa
//  conversation (`conversation == nil`, spec 2.3 §2), une source avant son message ou son favori. Supprimer les seules
//  racines (conversations, favoris) laissait ces orphelins en base, donc dans iCloud et sur les autres appareils, alors
//  que « Tout effacer partout » promet le contraire. Aujourd'hui (synchro éteinte) aucun chemin de l'app ne crée
//  d'orphelin : balayer aussi les orphelins ne change rien au comportement actuel.
//

import Foundation
import SwiftData
import Testing
@testable import Triva

@MainActor
@Suite("Tout effacer : aucun orphelin ne survit (messages, sources, sources de favoris)")
struct EraseOrphansTests {
    private let container: ModelContainer
    private let history: ChatHistoryStore
    private let favorites: FavoritesStore

    init() throws {
        container = try TrivaModelContainer.makeInMemory()
        let storage = TrivaStorage(container: container)
        history = ChatHistoryStore(storage: storage)
        favorites = FavoritesStore(storage: storage)
    }

    /// Lit depuis un contexte neuf : seul ce qui est réellement sauvegardé compte.
    private func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<T>())
    }

    /// Insère, sans parent, un message (avec une source) et une source seule, comme un import CloudKit incomplet.
    private func insertHistoryOrphans() throws {
        let context = container.mainContext
        let orphanMessage = StoredMessage(role: .assistant, text: "texte privé arrivé sans sa conversation", createdAt: .now, order: 0)
        context.insert(orphanMessage)
        let attached = StoredSource(title: "Source du message orphelin", url: "https://example.com/a", snippet: nil, order: 0)
        context.insert(attached)
        attached.message = orphanMessage
        context.insert(StoredSource(title: "Source arrivée seule", url: "https://example.com/b", snippet: nil, order: 0))
        try context.save()
    }

    @Test("Historique : les messages et sources sans conversation sont effacés aussi")
    func historyDeleteAllRemovesOrphans() throws {
        let conversation = try history.createConversation(firstQuestion: "Question")
        try history.appendUserMessage(to: conversation, text: "Question")
        try insertHistoryOrphans()
        #expect(try count(StoredMessage.self) == 2)
        #expect(try count(StoredSource.self) == 2)

        try history.deleteAll()

        #expect(try count(StoredConversation.self) == 0)
        #expect(try count(StoredMessage.self) == 0)
        #expect(try count(StoredSource.self) == 0)
    }

    @Test("Favoris : les sources sans favori sont effacées aussi, l'historique n'est pas touché")
    func favoritesDeleteAllRemovesOrphanSources() throws {
        let conversation = try history.createConversation(firstQuestion: "Question")
        try history.appendUserMessage(to: conversation, text: "Question")
        let context = container.mainContext
        let favorite = StoredFavorite(messageID: UUID(), conversationID: nil, question: "Q", answer: "R", savedAt: .now)
        context.insert(favorite)
        let attached = StoredFavoriteSource(title: "Source du favori", url: "https://example.com/c", snippet: nil, order: 0)
        context.insert(attached)
        attached.favorite = favorite
        context.insert(StoredFavoriteSource(title: "Source de favori arrivée seule", url: "https://example.com/d", snippet: nil, order: 0))
        try context.save()
        #expect(try count(StoredFavoriteSource.self) == 2)

        try favorites.deleteAll()

        #expect(try count(StoredFavorite.self) == 0)
        #expect(try count(StoredFavoriteSource.self) == 0)
        #expect(try count(StoredConversation.self) == 1)
        #expect(try count(StoredMessage.self) == 1)
    }

    @Test("Effacer l'historique ne touche pas les sources des favoris (types distincts)")
    func historyDeleteAllKeepsFavoriteSources() throws {
        let context = container.mainContext
        let favorite = StoredFavorite(messageID: UUID(), conversationID: nil, question: "Q", answer: "R", savedAt: .now)
        context.insert(favorite)
        let attached = StoredFavoriteSource(title: "Source du favori", url: "https://example.com/e", snippet: nil, order: 0)
        context.insert(attached)
        attached.favorite = favorite
        try context.save()

        try history.deleteAll()

        #expect(try count(StoredFavorite.self) == 1)
        #expect(try count(StoredFavoriteSource.self) == 1)
    }
}
