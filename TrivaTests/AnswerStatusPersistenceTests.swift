//
//  AnswerStatusPersistenceTests.swift
//  TrivaTests
//
//  Mission W32 (08/12) : une réponse interrompue ou en échec le reste une fois enregistrée (historique, relecture,
//  Handoff, favoris), et une ancienne réponse sans issue enregistrée se lit « terminée ».
//

import Foundation
import SwiftData
import Testing
@testable import Triva

@MainActor
@Suite("Issue d'une réponse enregistrée (W32)")
struct AnswerStatusPersistenceTests {
    // MARK: Historique

    @Test("L'issue est écrite et relue depuis un contexte neuf", arguments: StoredAnswerStatus.allCases)
    func statusRoundTripsThroughTheStore(status: StoredAnswerStatus) throws {
        let store = try historyMakeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: historyDate(0))
        let written = try store.appendAssistantMessage(to: conversation, text: "Début", status: status, now: historyDate(1))

        let reread = try #require(try historyFreshContext(store).fetch(FetchDescriptor<StoredMessage>()).first { $0.id == written.id })
        #expect(reread.answerStatus == status)
        #expect(reread.text == "Début")
    }

    @Test("Sans issue précisée, une réponse est enregistrée terminée")
    func defaultStatusIsCompleted() throws {
        let store = try historyMakeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: historyDate(0))
        let written = try store.appendAssistantMessage(to: conversation, text: "Réponse", now: historyDate(1))
        #expect(written.answerStatus == .completed)
        #expect(written.answerStatusRaw == "completed")
    }

    /// Valeur vide (ce que donnerait une colonne ajoutée sans défaut) ou inconnue (version ultérieure de l'app) : la
    /// lecture d'avant W32, « terminée », jamais une marque inventée ni un plantage.
    @Test("Ancienne donnée sans issue, ou issue inconnue : terminée", arguments: ["", "abandoned", "FAILED"])
    func missingOrUnknownRawValueReadsAsCompleted(raw: String) throws {
        let store = try historyMakeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: historyDate(0))
        let written = try store.appendAssistantMessage(to: conversation, text: "Réponse", now: historyDate(1))
        written.answerStatusRaw = raw
        #expect(written.answerStatus == .completed)
        #expect(StoredAnswerStatus(storedRawValue: nil) == .completed)
    }

    // MARK: Relecture

    @Test("Un message relu reprend son issue", arguments: [
        (StoredAnswerStatus.completed, ChatViewModel.Message.Status.completed),
        (.interrupted, .interrupted),
        (.failed, .failed)
    ])
    func restoredMessageKeepsItsStatus(stored: StoredAnswerStatus, expected: ChatViewModel.Message.Status) throws {
        let store = try historyMakeStore()
        let conversation = try store.createConversation(firstQuestion: "Question", now: historyDate(0))
        let written = try store.appendAssistantMessage(to: conversation, text: "Début de réponse", status: stored, now: historyDate(1))

        let restored = ChatViewModel.restoredMessage(written, conversationID: conversation.id)

        #expect(restored.status == expected)
        #expect(restored.text == "Début de réponse")
        #expect(restored.storedMessageID == written.id)
    }

    @Test("Une réponse relue en échec ou interrompue ne sert pas de contexte au modèle ; une terminée, si")
    func onlyCompletedRestoredAnswersEnterTheHistory() throws {
        let store = try historyMakeStore()
        let conversation = try store.createConversation(firstQuestion: "Q1", now: historyDate(0))
        try store.appendUserMessage(to: conversation, text: "Q1", now: historyDate(0))
        try store.appendAssistantMessage(to: conversation, text: "R1 complète", now: historyDate(1))
        try store.appendUserMessage(to: conversation, text: "Q2", now: historyDate(2))
        try store.appendAssistantMessage(to: conversation, text: "R2 coupée", status: .failed, now: historyDate(3))
        try store.appendUserMessage(to: conversation, text: "Q3", now: historyDate(4))
        try store.appendAssistantMessage(to: conversation, text: "R3 arrêtée", status: .interrupted, now: historyDate(5))

        let thread = conversation.orderedMessages.map { ChatViewModel.restoredMessage($0, conversationID: conversation.id) }
        let history = ChatViewModel.classifierHistory(from: thread)

        #expect(history.map(\.content) == ["Q1", "R1 complète"])
    }

    // MARK: Mention

    @Test("La mention suit l'issue : interrompue, incomplète (avec bulle), sinon rien")
    func outcomeNotePresentation() {
        #expect(AnswerOutcomeNote.note(for: .interrupted, hasBubble: true) == .interrupted)
        #expect(AnswerOutcomeNote.note(for: .interrupted, hasBubble: false) == .interrupted)
        #expect(AnswerOutcomeNote.note(for: .failed, hasBubble: true) == .failed)
        #expect(AnswerOutcomeNote.note(for: .failed, hasBubble: false) == nil)
        #expect(AnswerOutcomeNote.note(for: .completed, hasBubble: true) == nil)
        #expect(AnswerOutcomeNote.note(for: .streaming, hasBubble: true) == nil)
        #expect(AnswerOutcomeNote.note(for: .noReliableSources, hasBubble: true) == nil)

        #expect(AnswerOutcomeNote.note(for: StoredAnswerStatus.completed) == nil)
        #expect(AnswerOutcomeNote.note(for: StoredAnswerStatus.interrupted) == .interrupted)
        #expect(AnswerOutcomeNote.note(for: StoredAnswerStatus.failed) == .failed)

        #expect(AnswerOutcomeNote.interrupted.text == ChatViewModel.interruptedAnswerMessage)
        #expect(AnswerOutcomeNote.failed.text == "Réponse incomplète")
        #expect(AnswerOutcomeNote.interrupted.accessibilityIdentifier != AnswerOutcomeNote.failed.accessibilityIdentifier)
    }

    // MARK: Handoff

    @Test("Handoff : l'issue d'une réponse non aboutie fait l'aller-retour et s'enregistre")
    func handoffRoundTripKeepsTheStatus() throws {
        var snapshot = HandoffFixtures.snapshot(pairs: 2)
        snapshot.messages[1].answerStatus = StoredAnswerStatus.failed.rawValue
        snapshot.messages[3].answerStatus = StoredAnswerStatus.interrupted.rawValue

        let data = try HandoffSnapshotCodec.encodeUnchecked(snapshot)
        let decoded = try HandoffSnapshotCodec.decode(data, expectedConversationID: snapshot.id)
        #expect(decoded.messages.map(\.answerStatus) == [nil, "failed", nil, "interrupted"])

        let store = try historyMakeStore()
        try store.importHandoff(decoded)
        let stored = try #require(try store.conversation(with: snapshot.id)).orderedMessages
        #expect(stored.map(\.answerStatus) == [.completed, .failed, .completed, .interrupted])

        // Sens envoi : depuis la base, une réponse terminée n'écrit rien (format de la version 1 inchangé).
        let fromStore = HandoffConversationSnapshot(conversation: try #require(try store.conversation(with: snapshot.id)))
        #expect(fromStore.messages.map(\.answerStatus) == [nil, "failed", nil, "interrupted"])
    }

    @Test("Handoff : discussion sans le champ (appareil plus ancien) lue « terminée », format v1 intact")
    func handoffWithoutTheFieldReadsAsCompleted() throws {
        let snapshot = HandoffFixtures.snapshot(pairs: 1)
        let data = try HandoffSnapshotCodec.encodeUnchecked(snapshot)
        #expect(String(decoding: data, as: UTF8.self).contains("answerStatus") == false)
        #expect(HandoffSnapshotCodec.version == 1)

        let decoded = try HandoffSnapshotCodec.decode(data, expectedConversationID: snapshot.id)
        #expect(decoded.messages.allSatisfy { $0.answerStatus == nil })
        let store = try historyMakeStore()
        try store.importHandoff(decoded)
        let stored = try #require(try store.conversation(with: snapshot.id)).orderedMessages
        #expect(stored.allSatisfy { $0.answerStatus == .completed })
    }

    @Test("Handoff : issue inconnue, « terminée » explicite ou posée sur une question : ignorée, jamais un rejet")
    func handoffIgnoresUnknownOrMisplacedStatus() throws {
        var snapshot = HandoffFixtures.snapshot(pairs: 2)
        snapshot.messages[0].answerStatus = "failed"
        snapshot.messages[1].answerStatus = "explosé"
        snapshot.messages[3].answerStatus = "completed"

        let decoded = try HandoffSnapshotCodec.decode(try HandoffSnapshotCodec.encodeUnchecked(snapshot), expectedConversationID: snapshot.id)

        #expect(decoded.messages.map(\.answerStatus) == [nil, nil, nil, nil])
    }

    // MARK: Favoris

    @Test("Un favori recopie l'issue de la réponse, par les deux chemins de marquage")
    func favoriteCopiesTheStatus() throws {
        let stores = try ChatViewModelTests.PersistenceStores()
        let conversation = try stores.history.createConversation(firstQuestion: "Question", now: historyDate(0))
        let failed = try stores.history.appendAssistantMessage(to: conversation, text: "Début", status: .failed, now: historyDate(1))

        let fromMessage = try stores.favorites.mark(failed, now: historyDate(2))
        #expect(fromMessage.answerStatus == .failed)
        let content = FavoritePresentation.detailContent(copying: fromMessage)
        #expect(content.status == .failed)
        #expect(FavoritePresentation.answerSnapshot(of: content).state == .failed)

        let byFields = try stores.favorites.mark(
            messageID: UUID(), conversationID: conversation.id, question: "Q", answer: "Début",
            status: .interrupted, now: historyDate(3)
        )
        #expect(byFields.answerStatus == .interrupted)
        #expect(ChatViewModel.storedStatus(of: .interrupted) == .interrupted)
        #expect(ChatViewModel.storedStatus(of: .failed) == .failed)
        #expect(ChatViewModel.storedStatus(of: .completed) == .completed)
    }
}
