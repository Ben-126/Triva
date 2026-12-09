//
//  ChatViewModelRerunTests.swift
//  TrivaTests
//
//  Défaut 2 de la revue moteurs (09/12) : une relance (« Lire cette page », « Réessayer », reprise automatique,
//  « Relancer en mode Rapide ») qui ne produit aucun texte ne doit jamais effacer l'ancienne réponse, ni dans le fil
//  ni dans l'historique. L'ancienne n'est remplacée qu'au moment où la nouvelle est enregistrée.
//

import Foundation
import Testing
@testable import Triva

extension ChatViewModelTests {
    /// Moteur changeable entre deux échanges : la première réponse, puis la relance.
    final class SwitchableProvider {
        var current: any AIGenerating
        var failsResolution = false
        init(_ provider: any AIGenerating) { current = provider }
    }

    /// Réponses de l'assistant enregistrées dans l'unique conversation, dans l'ordre.
    private func storedAnswers(_ stores: PersistenceStores) throws -> [StoredMessage] {
        let conversation = try #require(try stores.onlyConversation())
        return conversation.orderedMessages.filter { $0.role == .assistant }
    }

    @Test("Relance arrêtée avant le premier mot : l'ancienne réponse reste dans le fil et dans l'historique")
    func rerunStoppedBeforeFirstWordKeepsPreviousAnswer() async throws {
        let stores = try PersistenceStores()
        let box = SwitchableProvider(MockStreamingAIGenerating(chunks: ["Réponse initiale."]))
        let viewModel = makeViewModel(resolveProvider: { box.current }, stores: stores)
        await viewModel.send(query: "Que dit l'article ?")
        let previous = try #require(viewModel.messages.last)
        let previousStoredID = try #require(previous.storedMessageID)

        let controllable = ControllableStreamingAIGenerating()
        box.current = controllable
        let task = Task { await viewModel.regenerateLastAnswerWithReadPages() }
        guard await waitForContinuation(controllable) != nil else {
            task.cancel()
            return
        }
        task.cancel()
        await task.value

        let answer = try #require(viewModel.messages.last)
        #expect(viewModel.messages.count == 2)
        #expect(answer.id == previous.id)
        #expect(answer.text == "Réponse initiale.")
        #expect(answer.status == .completed)
        #expect(answer.storedMessageID == previousStoredID)
        let saved = try storedAnswers(stores)
        #expect(saved.map(\.id) == [previousStoredID])
        #expect(saved.first?.text == "Réponse initiale.")
        #expect(saved.first?.answerStatus == .completed)
    }

    @Test("Relance en erreur sans aucun texte : l'ancienne réponse reste dans le fil et dans l'historique")
    func rerunFailingWithoutTextKeepsPreviousAnswer() async throws {
        let stores = try PersistenceStores()
        let box = SwitchableProvider(MockStreamingAIGenerating(chunks: ["Réponse initiale."]))
        let viewModel = makeViewModel(resolveProvider: { box.current }, stores: stores)
        await viewModel.send(query: "Que dit l'article ?")
        let previous = try #require(viewModel.messages.last)
        let previousStoredID = try #require(previous.storedMessageID)

        box.current = MockStreamingAIGenerating(chunks: [], midStreamFailure: MockError.midStreamFailure)
        await viewModel.regenerateLastAnswerWithReadPages()

        let answer = try #require(viewModel.messages.last)
        #expect(answer.id == previous.id)
        #expect(answer.text == "Réponse initiale.")
        #expect(answer.status == .completed)
        #expect(answer.storedMessageID == previousStoredID)
        #expect(viewModel.errorDescription != nil)
        let saved = try storedAnswers(stores)
        #expect(saved.map(\.id) == [previousStoredID])
        #expect(saved.first?.answerStatus == .completed)
    }

    @Test("Relance dont le moteur ne se résout pas : l'ancienne réponse reste")
    func rerunFailingBeforeStreamKeepsPreviousAnswer() async throws {
        let stores = try PersistenceStores()
        let box = SwitchableProvider(MockStreamingAIGenerating(chunks: ["Réponse initiale."]))
        let viewModel = makeViewModel(resolveProvider: {
            if box.failsResolution { throw MockError.providerResolutionFailed }
            return box.current
        }, stores: stores)
        await viewModel.send(query: "Que dit l'article ?")
        let previousStoredID = try #require(viewModel.messages.last?.storedMessageID)

        box.failsResolution = true
        await viewModel.regenerateLastAnswerWithReadPages()

        #expect(viewModel.messages.last?.text == "Réponse initiale.")
        #expect(viewModel.messages.last?.status == .completed)
        #expect(try storedAnswers(stores).map(\.id) == [previousStoredID])
    }

    @Test("Relance réussie : l'ancienne réponse est remplacée, une seule réponse enregistrée, favori gardé")
    func successfulRerunReplacesPreviousAnswer() async throws {
        let stores = try PersistenceStores()
        let box = SwitchableProvider(MockStreamingAIGenerating(chunks: ["Réponse initiale."]))
        let viewModel = makeViewModel(resolveProvider: { box.current }, stores: stores)
        await viewModel.send(query: "Que dit l'article ?")
        let previous = try #require(viewModel.messages.last)
        let previousStoredID = try #require(previous.storedMessageID)
        viewModel.toggleFavorite(messageID: previous.id)
        #expect(try stores.favorites.favoritedMessageIDs() == [previousStoredID])

        box.current = MockStreamingAIGenerating(chunks: ["Nouvelle réponse."])
        await viewModel.regenerateLastAnswerWithReadPages()

        let answer = try #require(viewModel.messages.last)
        #expect(answer.id == previous.id)
        #expect(answer.text == "Nouvelle réponse.")
        let newStoredID = try #require(answer.storedMessageID)
        #expect(newStoredID != previousStoredID)
        let saved = try storedAnswers(stores)
        #expect(saved.map(\.id) == [newStoredID])
        #expect(saved.first?.text == "Nouvelle réponse.")
        // Comportement d'avant gardé : le favori est une copie, il survit à la suppression du message remplacé.
        #expect(try stores.favorites.favoritedMessageIDs() == [previousStoredID])
    }

    @Test("« Réessayer » arrêté avant le premier mot : la réponse interrompue reste, avec son statut")
    func interruptedRetryStoppedKeepsInterruptedAnswer() async throws {
        let stores = try PersistenceStores()
        let first = ControllableStreamingAIGenerating()
        let box = SwitchableProvider(first)
        let viewModel = makeViewModel(resolveProvider: { box.current }, stores: stores)
        let sendTask = Task { await viewModel.send(query: "Question longue") }
        guard let continuation = await waitForContinuation(first) else {
            sendTask.cancel()
            return
        }
        continuation.yield("Début de réponse")
        await waitUntil("1er snapshot affiché") { viewModel.messages.last?.text == "Début de réponse" }
        sendTask.cancel()
        await sendTask.value
        let interrupted = try #require(viewModel.messages.last)
        #expect(interrupted.status == .interrupted)
        let previousStoredID = try #require(interrupted.storedMessageID)

        let second = ControllableStreamingAIGenerating()
        box.current = second
        let retryTask = Task { await viewModel.retryInterrupted(messageID: interrupted.id) }
        guard await waitForContinuation(second) != nil else {
            retryTask.cancel()
            return
        }
        retryTask.cancel()
        await retryTask.value

        let answer = try #require(viewModel.messages.last)
        #expect(answer.text == "Début de réponse")
        #expect(answer.status == .interrupted)
        #expect(viewModel.canRetryInterrupted(answer))
        let saved = try storedAnswers(stores)
        #expect(saved.map(\.id) == [previousStoredID])
        #expect(saved.first?.answerStatus == .interrupted)
    }

    @Test("« Relancer en mode Rapide » en échec : l'état « Aucune source fiable » revient, toujours enregistré")
    func failedQuickRetryKeepsNoReliableSourcesState() async throws {
        let stores = try PersistenceStores()
        let conversation = try stores.history.createConversation(firstQuestion: "Que pensent les gens de ce film ?")
        try stores.history.appendUserMessage(to: conversation, text: "Que pensent les gens de ce film ?")
        let stored = try stores.history.appendNoReliableSourcesMessage(
            to: conversation, text: ChatViewModel.noReliableSourcesMessage
        )
        let box = SwitchableProvider(MockStreamingAIGenerating(chunks: ["x"]))
        box.failsResolution = true
        let viewModel = makeViewModel(resolveProvider: {
            if box.failsResolution { throw MockError.providerResolutionFailed }
            return box.current
        }, stores: stores)
        #expect(viewModel.loadConversation(id: conversation.id))
        let previous = try #require(viewModel.messages.last)

        await viewModel.retryInQuickMode(messageID: previous.id)

        let answer = try #require(viewModel.messages.last)
        #expect(answer.status == .noReliableSources)
        #expect(answer.storedMessageID == stored.id)
        #expect(viewModel.canRetryInQuickMode(answer))
        #expect(try storedAnswers(stores).map(\.id) == [stored.id])
    }
}
