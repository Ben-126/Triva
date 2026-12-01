//
//  MessageOrderingTests.swift
//  TrivaTests
//
//  Chantier 2.3, K2 : deux appareils qui posent chacun une question hors ligne peuvent produire deux messages
//  de même `order`. L'affichage doit rester déterministe : tri par (order, createdAt, id).
//

import Testing
import Foundation
import SwiftData
@testable import Triva

@MainActor
@Suite("Ordre des messages : égalités d'order")
struct MessageOrderingTests {
    private func message(_ id: UInt8, order: Int, at seconds: TimeInterval) -> StoredMessage {
        StoredMessage(
            id: UUID(uuid: (id, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)),
            role: .user,
            text: "m\(id)",
            createdAt: Date(timeIntervalSince1970: seconds),
            order: order
        )
    }

    /// Le conteneur est rendu avec la conversation : s'il est libéré, SwiftData détruit les modèles (plantage).
    private func attach(_ messages: [StoredMessage]) throws -> (container: ModelContainer, conversation: StoredConversation) {
        let container = try TrivaModelContainer.makeInMemory()
        let context = container.mainContext
        let conversation = StoredConversation(title: "T", createdAt: .now, updatedAt: .now)
        context.insert(conversation)
        for message in messages {
            context.insert(message)
            message.conversation = conversation
        }
        try context.save()
        return (container, conversation)
    }

    @Test("L'ordre normal ne change pas : order croissant")
    func plainOrder() throws {
        let (container, conversation) = try attach([message(3, order: 2, at: 30), message(1, order: 0, at: 10), message(2, order: 1, at: 20)])
        #expect(conversation.orderedMessages.map(\.text) == ["m1", "m2", "m3"])
        withExtendedLifetime(container) {}
    }

    @Test("Même order : le plus ancien d'abord (createdAt), quel que soit l'ordre d'insertion")
    func tieBrokenByDate() throws {
        let (container, conversation) = try attach([message(2, order: 1, at: 50), message(1, order: 1, at: 40), message(3, order: 0, at: 99)])
        #expect(conversation.orderedMessages.map(\.text) == ["m3", "m1", "m2"])
        withExtendedLifetime(container) {}
    }

    @Test("Même order et même date : départage par identifiant, toujours le même résultat")
    func tieBrokenById() throws {
        let (firstContainer, first) = try attach([message(9, order: 1, at: 5), message(4, order: 1, at: 5), message(6, order: 1, at: 5)])
        let (secondContainer, second) = try attach([message(6, order: 1, at: 5), message(9, order: 1, at: 5), message(4, order: 1, at: 5)])
        #expect(first.orderedMessages.map(\.text) == second.orderedMessages.map(\.text))
        #expect(first.orderedMessages.map(\.text) == ["m4", "m6", "m9"])
        withExtendedLifetime((firstContainer, secondContainer)) {}
    }

    @Test("La question suivante prend max(order) + 1, même avec des égalités")
    func nextOrderAfterTies() throws {
        let container = try TrivaModelContainer.makeInMemory()
        let store = ChatHistoryStore(container: container)
        let conversation = try store.createConversation(title: "T")
        let context = container.mainContext
        for id in [UInt8(1), 2] {
            let twin = message(id, order: 4, at: Double(id))
            context.insert(twin)
            twin.conversation = conversation
        }
        try context.save()
        let next = try store.appendUserMessage(to: conversation, text: "suite")
        #expect(next.order == 5)
    }

    @Test("Un message sans conversation (arrivé avant elle) n'apparaît dans aucune conversation et n'est pas supprimé")
    func orphanIsIgnoredButKept() throws {
        let container = try TrivaModelContainer.makeInMemory()
        let store = ChatHistoryStore(container: container)
        let conversation = try store.createConversation(title: "T")
        let orphan = message(7, order: 0, at: 1)
        container.mainContext.insert(orphan)
        try container.mainContext.save()
        #expect(conversation.orderedMessages.isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<StoredMessage>()) == 1)
    }
}
