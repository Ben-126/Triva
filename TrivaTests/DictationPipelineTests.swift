//
//  DictationPipelineTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §6 A : un faux `SpeechTranscribing` rejoue un scénario à travers la machine
//  d'états et la fusion du brouillon. Le contrôleur lui-même (mission C) n'existe pas encore :
//  `Run` en reprend juste la boucle, pour vérifier que les pièces de A s'emboîtent.
//

import Testing
import Foundation
@testable import Triva

@Suite("Dictée : scénarios de bout en bout (faux transcripteur)")
struct DictationPipelineTests {

    /// Résultat d'un scénario.
    struct Outcome {
        var draft: String
        var state: DictationState
        var states: [DictationState]
    }

    /// Joue la dictée comme le fera le contrôleur : événements dans la machine, morceaux dans la fusion.
    /// `stopAfterChunks` : appelle `stop()` après ce nombre de morceaux reçus.
    private func run(
        _ transcriber: ScriptedSpeechTranscriber,
        base: String = "",
        stopAfterChunks: Int? = nil
    ) async throws -> Outcome {
        var state = DictationMachine.next(.idle, .startRequested)
        var states = [state]
        func send(_ event: DictationEvent) {
            state = DictationMachine.next(state, event)
            if states.last != state { states.append(state) }
        }

        send(.permissionGranted)
        let readiness = try await transcriber.prepare(locale: Locale(identifier: "fr_FR"))
        if readiness == .modelDownloadRequired {
            try await transcriber.installModel { _ in }
        }
        send(.modelReady)

        var merger = DictationDraftMerger(base: base)
        var received = 0
        do {
            let stream = try await transcriber.transcribe()
            for try await chunk in stream {
                merger = merger.applying(chunk)
                received += 1
                if !chunk.isFinal { send(.partialText(chunk.text)) }
                if received == stopAfterChunks {
                    send(.stopRequested)
                    await transcriber.stop()
                }
            }
            send(.finished)
        } catch {
            send(.failed(DictationFailure.from(error)))
        }
        return Outcome(draft: merger.text, state: state, states: states)
    }

    @Test("Provisoires puis finaux : le texte se construit et la machine revient au repos")
    func fullScenario() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [
            .chunk("bon", isFinal: false),
            .chunk("bonjour", isFinal: false),
            .chunk("Bonjour,", isFinal: true),
            .chunk("tout", isFinal: false),
            .chunk("tout le monde", isFinal: true),
            .finish,
        ])
        let outcome = try await run(transcriber)
        #expect(outcome.draft == "Bonjour, tout le monde")
        #expect(outcome.state == .idle)
        #expect(outcome.states.first == .requestingPermission)
        #expect(outcome.states.contains(.listening(partial: "bonjour")))
    }

    @Test("Le texte déjà tapé est gardé et la dictée vient après")
    func keepsTypedText() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [
            .chunk("la capitale", isFinal: false),
            .chunk("la capitale du Japon ?", isFinal: true),
        ])
        let outcome = try await run(transcriber, base: "Quelle est")
        #expect(outcome.draft == "Quelle est la capitale du Japon ?")
    }

    @Test("Un arrêt au milieu : les derniers résultats finalisés arrivent quand même")
    func stopInTheMiddleKeepsLateFinals() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [
            .chunk("bon", isFinal: false),
            .waitForStop,
            .chunk("Bonjour", isFinal: true),
            .finish,
        ])
        let outcome = try await run(transcriber, stopAfterChunks: 1)
        #expect(outcome.draft == "Bonjour")
        #expect(outcome.state == .idle)
        #expect(outcome.states.contains(.finishing))
        #expect(await transcriber.stopCount == 1)
    }

    @Test("Une erreur au milieu : le texte déjà reconnu est gardé et la machine passe en échec")
    func errorKeepsRecognizedText() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [
            .chunk("Bonjour", isFinal: true),
            .fail(.microphoneBusy),
        ])
        let outcome = try await run(transcriber)
        #expect(outcome.draft == "Bonjour")
        #expect(outcome.state == .failed(.microphoneBusy))
    }

    @Test("Un flux qui se termine sans rien dire laisse le brouillon intact")
    func silenceLeavesDraftUntouched() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [.finish])
        let outcome = try await run(transcriber, base: "Salut")
        #expect(outcome.draft == "Salut")
        #expect(outcome.state == .idle)
    }

    @Test("Modèle à télécharger : l'installation est lancée avant l'écoute")
    func installsModelWhenNeeded() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [.chunk("Oui", isFinal: true)], readiness: .modelDownloadRequired)
        let outcome = try await run(transcriber)
        #expect(await transcriber.installCount == 1)
        #expect(outcome.draft == "Oui")
    }

    @Test("Modèle déjà là : aucune installation")
    func skipsInstallWhenReady() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [.chunk("Oui", isFinal: true)], readiness: .ready)
        _ = try await run(transcriber)
        #expect(await transcriber.installCount == 0)
    }

    @Test("La langue demandée est transmise à la préparation")
    func localeIsForwarded() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [.finish])
        _ = try await run(transcriber)
        #expect(await transcriber.preparedLocale?.identifier == "fr_FR")
    }

    @Test("Langue non prise en charge : la préparation échoue avec le bon texte")
    func prepareFailureSurfaces() async {
        let transcriber = ScriptedSpeechTranscriber(script: [.finish], prepareFailure: .localeUnsupported)
        await #expect(throws: DictationFailure.localeUnsupported) {
            _ = try await transcriber.prepare(locale: Locale(identifier: "xx"))
        }
    }

    @Test("Annuler coupe le flux sans plus rien émettre")
    func cancelStopsEmitting() async throws {
        let transcriber = ScriptedSpeechTranscriber(script: [
            .chunk("avant", isFinal: false),
            .waitForStop,
            .chunk("après", isFinal: true),
        ])
        let stream = try await transcriber.transcribe()
        var received: [String] = []
        for try await chunk in stream {
            received.append(chunk.text)
            await transcriber.cancel()
        }
        #expect(received == ["avant"])
        #expect(await transcriber.cancelCount == 1)
    }
}
