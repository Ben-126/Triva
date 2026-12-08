//
//  ChatViewModelAnswerStatusTests.swift
//  TrivaTests
//
//  Mission W32 (08/12) : de la rédaction à l'historique, une réponse garde son issue (terminée, interrompue, en échec),
//  et la conversation rouverte la montre telle quelle.
//

import Foundation
import Testing
@testable import Triva

extension ChatViewModelTests {
    @Test("W32 : erreur pendant le flux -> réponse enregistrée « en échec », relue « en échec »")
    func midStreamFailureIsSavedAsFailed() async throws {
        let stores = try PersistenceStores()
        let aiProvider = MockStreamingAIGenerating(chunks: ["premier morceau"], midStreamFailure: MockError.midStreamFailure)
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: stores)

        await viewModel.send(query: "requête")

        let conversation = try #require(try stores.onlyConversation())
        let saved = try #require(conversation.orderedMessages.last)
        #expect(saved.text == "premier morceau")
        #expect(saved.answerStatus == .failed)

        let reopened = makeViewModel(resolveProvider: { MockStreamingAIGenerating() }, stores: stores)
        #expect(reopened.loadConversation(id: conversation.id))
        #expect(reopened.messages.last?.status == .failed)
        #expect(reopened.messages.last?.text == "premier morceau")
    }

    @Test("W32 : réponse arrêtée -> enregistrée « interrompue », relue avec « Réessayer »")
    func stoppedAnswerIsSavedAsInterrupted() async throws {
        let stores = try PersistenceStores()
        let aiProvider = ControllableStreamingAIGenerating()
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: stores)

        let task = Task { await viewModel.send(query: "Question longue") }
        guard let continuation = await waitForContinuation(aiProvider) else {
            task.cancel()
            return
        }
        continuation.yield("Début de réponse")
        await waitUntil("1er snapshot affiché") { viewModel.messages.last?.text == "Début de réponse" }
        task.cancel()
        await task.value

        let conversation = try #require(try stores.onlyConversation())
        #expect(conversation.orderedMessages.last?.answerStatus == .interrupted)

        let reopened = makeViewModel(resolveProvider: { MockStreamingAIGenerating() }, stores: stores)
        #expect(reopened.loadConversation(id: conversation.id))
        let answer = try #require(reopened.messages.last)
        #expect(answer.status == .interrupted)
        #expect(reopened.canRetryInterrupted(answer))
    }

    @Test("W32 : réponse terminée -> enregistrée et relue « terminée »")
    func completedAnswerIsSavedAsCompleted() async throws {
        let stores = try PersistenceStores()
        let aiProvider = MockStreamingAIGenerating(chunks: ["Une réponse complète."])
        let viewModel = makeViewModel(resolveProvider: { aiProvider }, stores: stores)

        await viewModel.send(query: "requête")

        let conversation = try #require(try stores.onlyConversation())
        #expect(conversation.orderedMessages.last?.answerStatus == .completed)
        let reopened = makeViewModel(resolveProvider: { MockStreamingAIGenerating() }, stores: stores)
        #expect(reopened.loadConversation(id: conversation.id))
        #expect(reopened.messages.last?.status == .completed)
    }
}
