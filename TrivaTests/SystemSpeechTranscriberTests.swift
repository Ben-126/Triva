//
//  SystemSpeechTranscriberTests.swift
//  TrivaTests
//
//  AUCUN test n'ouvre le micro ni ne télécharge de modèle (spec 2.7, §0 : invite TCC interdite).
//  On vérifie ici seulement ce qui ne dépend pas du matériel.
//

import Testing
import Foundation
import Speech
@testable import Triva

@Suite("Dictée : transcripteur système (sans micro)")
struct SystemSpeechTranscriberTests {

    @Test("Le transcripteur système respecte le protocole")
    func conformsToProtocol() {
        let transcriber: any SpeechTranscribing = SystemSpeechTranscriber()
        _ = transcriber
    }

    @Test("Arrêter ou annuler sans avoir commencé ne plante pas et ne bloque pas")
    func stopAndCancelBeforeStart() async {
        let transcriber = SystemSpeechTranscriber()
        await transcriber.stop()
        await transcriber.cancel()
        await transcriber.stop()
    }

    @Test("Écouter sans préparation échoue tout de suite, sans toucher au micro")
    func transcribeWithoutPrepare() async {
        let transcriber = SystemSpeechTranscriber()
        await #expect(throws: DictationFailure.unknown) {
            _ = try await transcriber.transcribe()
        }
    }

    @Test("Le préréglage est la dictée courte progressive de la spec")
    func presetIsProgressiveShortDictation() {
        #expect(SystemSpeechTranscriber.preset == DictationTranscriber.Preset.progressiveShortDictation)
    }

    @Test("Le préréglage renvoie des résultats provisoires (le chemin « provisoire remplacé » sert vraiment)")
    func presetReportsVolatileResults() {
        let reporting = SystemSpeechTranscriber.preset.reportingOptions
        #expect(reporting.contains(.volatileResults))
    }

    @Test("Le délai d'attente de la finalisation est borné")
    func finalizeTimeoutIsBounded() {
        #expect(SystemSpeechTranscriber.finalizeTimeout > .zero)
        #expect(SystemSpeechTranscriber.finalizeTimeout <= .seconds(5))
    }
}
