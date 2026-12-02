//
//  AnswerSpeakingTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission D) : le point d'entrée « lire cette réponse » (bouton et lecture automatique de C).
//

import Foundation
import Testing
@testable import Triva

@Suite("Lire une réponse")
@MainActor
struct AnswerSpeakingTests {
    private func makeCenter() -> (SpeechPlaybackCenter, FakeSpeechSynthesizer) {
        let synth = FakeSpeechSynthesizer()
        return (SpeechPlaybackCenter(synthesizer: synth, languageResolver: { _ in "fr-FR" }), synth)
    }

    @Test("Une réponse d'assistant est lue sous son identifiant, corps seul")
    func readsBody() {
        let (center, synth) = makeCenter()
        let message = ChatViewModel.Message(role: .assistant, text: "Paris est la capitale.")
        #expect(AnswerSpeaking.read(message, using: center))
        #expect(center.state(for: message.id) == .speaking)
        #expect(synth.requests.first?.utterances == ["Paris est la capitale."])
    }

    @Test("Le TL;DR est lu avant le corps, jamais le raisonnement")
    func readsTLDRThenBody() {
        let (center, synth) = makeCenter()
        let message = ChatViewModel.Message(
            role: .assistant,
            text: "<think>Je réfléchis en secret.</think><tldr>Réponse courte.</tldr>Le détail complet."
        )
        #expect(AnswerSpeaking.read(message, using: center))
        let spoken = synth.requests.first?.utterances ?? []
        #expect(spoken.first == "Réponse courte.")
        #expect(spoken.contains("Le détail complet."))
        #expect(!spoken.joined().contains("secret"))
    }

    @Test("Aucune mention « IA » n'est lue : le texte lu ne contient pas la mention écrite")
    func noAIMarkingSpoken() {
        let (center, synth) = makeCenter()
        let message = ChatViewModel.Message(role: .assistant, text: "Bonjour.")
        AnswerSpeaking.read(message, using: center)
        let spoken = (synth.requests.first?.utterances ?? []).joined()
        #expect(!spoken.localizedCaseInsensitiveContains("générée par"))
    }

    @Test("Une question (rôle utilisateur) n'est jamais lue")
    func userMessageIsNotRead() {
        let (center, synth) = makeCenter()
        let message = ChatViewModel.Message(role: .user, text: "Quelle heure est-il ?")
        #expect(!AnswerSpeaking.read(message, using: center))
        #expect(center.current == nil)
        #expect(synth.requests.isEmpty)
    }

    @Test("Une réponse vide ne lance rien et ne coupe pas la lecture en cours")
    func emptyAnswerKeepsCurrent() {
        let (center, synth) = makeCenter()
        let first = ChatViewModel.Message(role: .assistant, text: "Une réponse.")
        AnswerSpeaking.read(first, using: center)
        let empty = ChatViewModel.Message(role: .assistant, text: "")
        #expect(!AnswerSpeaking.read(empty, using: center))
        #expect(center.state(for: first.id) == .speaking)
        #expect(synth.requests.count == 1)
    }

    @Test("Lire une seconde réponse remplace la première")
    func secondReplacesFirst() {
        let (center, _) = makeCenter()
        let first = ChatViewModel.Message(role: .assistant, text: "Première.")
        let second = ChatViewModel.Message(role: .assistant, text: "Seconde.")
        AnswerSpeaking.read(first, using: center)
        AnswerSpeaking.read(second, using: center)
        #expect(center.state(for: first.id) == nil)
        #expect(center.state(for: second.id) == .speaking)
    }

    @Test("La fermeture exposée à ChatView a la forme attendue et ne lit pas une question")
    func exposedClosureShape() {
        let reader: AnswerSpeaking.Reader = AnswerSpeaking.readAloud
        let question = ChatViewModel.Message(role: .user, text: "Salut")
        #expect(reader(question) == false)
    }
}
