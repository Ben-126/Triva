//
//  ImageClassifierTests.swift
//  TrivaTests
//
//  Photo d'un döner + « C'est quoi ? » (iPhone, 09/12) : la description d'Apple Intelligence partait sur un détail
//  (« La broche est soutenue par un manche »). Le descripteur reçoit désormais les étiquettes de classification de
//  Vision comme indices et doit nommer le sujet principal d'abord. Le vrai modèle n'est jamais appelé ici : seules les
//  règles pures (choix des étiquettes, texte de la demande, consignes) sont testées.
//

import Foundation
import Testing
@testable import Triva

@Suite("Images comprises — étiquettes de classification")
struct ImageClassifierTests {

    @Test("Étiquettes triées par confiance, soulignés remplacés, plafonnées")
    func labelsSortedAndCapped() {
        let candidates: [(identifier: String, confidence: Float)] = [
            ("food", 0.9), ("meat", 0.6), ("kebab", 0.8), ("street_food", 0.7),
            ("grill", 0.5), ("restaurant", 0.4), ("fire", 0.3),
        ]
        #expect(VisionImageClassifier.labels(from: candidates)
            == ["food", "kebab", "street food", "meat", "grill"])
    }

    @Test("Doublons et étiquettes vides retirés")
    func labelsDeduplicated() {
        let candidates: [(identifier: String, confidence: Float)] = [("dog", 0.9), ("", 0.8), ("dog", 0.7), ("_", 0.6)]
        #expect(VisionImageClassifier.labels(from: candidates) == ["dog"])
    }

    @Test("Aucune étiquette : liste vide")
    func noLabels() {
        #expect(VisionImageClassifier.labels(from: []).isEmpty)
    }

    @Test("Des octets qui ne sont pas une image : aucune étiquette, pas d'erreur")
    func garbageGivesNoLabels() async throws {
        let labels = try await VisionImageClassifier().classify(imageData: Data("pas une image".utf8))
        #expect(labels.isEmpty)
    }

    @Test("Demande sans indice : la demande simple")
    func promptWithoutHints() {
        #expect(AppleIntelligenceImageDescriber.prompt(labelHints: []) == AppleIntelligenceImageDescriber.basePrompt)
    }

    @Test("Demande avec indices : les étiquettes, présentées comme à vérifier")
    func promptWithHints() {
        let prompt = AppleIntelligenceImageDescriber.prompt(labelHints: ["food", "kebab"])
        #expect(prompt.hasPrefix(AppleIntelligenceImageDescriber.basePrompt))
        #expect(prompt.contains("food, kebab"))
        #expect(prompt.contains("à vérifier"))
    }

    @Test("Les consignes demandent de nommer le sujet principal d'abord", arguments: LegalLanguage.allCases)
    func instructionsAskMainSubjectFirst(language: LegalLanguage) {
        let instructions = AppleIntelligenceImageDescriber.instructions(for: language)
        #expect(instructions.contains("Commence par une phrase qui dit ce qu'est le sujet principal"))
        #expect(instructions.contains("N'identifie jamais une personne"))
    }

    @Test("La consigne de question sur pièce jointe demande de dire ce que c'est, pas un détail")
    func attachmentInstructionAsksIdentification() {
        #expect(SearchOrchestrator.attachmentQuestionInstruction.contains("commence par nommer son sujet principal"))
        #expect(SearchOrchestrator.attachmentQuestionInstruction.contains("pas un détail"))
    }
}
