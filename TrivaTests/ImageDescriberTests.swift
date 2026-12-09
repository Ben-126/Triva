//
//  ImageDescriberTests.swift
//  TrivaTests
//
//  W31 (V2) : description des images par Apple Intelligence sur l'appareil. Le vrai modèle n'est jamais appelé ici
//  (résultat variable selon la machine) : un faux descripteur pilote chaque cas, et les règles pures sont testées seules.
//

import Foundation
import FoundationModels
import Testing
@testable import Triva

/// Faux descripteur : rend `outcome`, après `delay` si donné (attente annulable, comme le vrai modèle).
private struct FakeDescriber: ImageDescribing {
    var outcome: ImageDescriptionOutcome
    var delay: Duration?

    func describeImage(inImageData data: Data) async throws -> ImageDescriptionOutcome {
        if let delay { try await Task.sleep(for: delay) }
        return outcome
    }
}

private struct FixedRecognizer: ImageTextRecognizing {
    var text: String

    func recognizeText(inImageData data: Data) async throws -> String { text }
}

/// Vision qui échoue, comme sur une image qu'il ne sait pas lire.
private struct FailingRecognizer: ImageTextRecognizing {
    func recognizeText(inImageData data: Data) async throws -> String { throw AttachmentExtractionError.invalidImage }
}

private let imageBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x00])

private func extractor(recognized: String, outcome: ImageDescriptionOutcome, delay: Duration? = nil) -> AttachmentTextExtractor {
    AttachmentTextExtractor(
        imageRecognizer: FixedRecognizer(text: recognized),
        imageDescriber: FakeDescriber(outcome: outcome, delay: delay)
    )
}

// MARK: - Extracteur

@Suite("Images comprises — extracteur")
struct ImageUnderstandingExtractorTests {
    @Test("Photo sans texte décrite : la description seule devient la pièce jointe")
    func descriptionOnly() async throws {
        let result = try await extractor(recognized: "", outcome: .described("  Un chien roux court sur une plage.  "))
            .extractImage(data: imageBytes, fileName: "chien.jpg")
        #expect(result.kind == .image)
        #expect(result.sections == [
            ExtractedTextSection(pageNumber: nil, text: "Description de l'image :\nUn chien roux court sur une plage."),
        ])
    }

    @Test("Vision échoue mais la description réussit : la description est gardée")
    func recognizerFailureKeepsDescription() async throws {
        let extractor = AttachmentTextExtractor(
            imageRecognizer: FailingRecognizer(),
            imageDescriber: FakeDescriber(outcome: .described("Un chat noir."), delay: nil)
        )
        let result = try await extractor.extractImage(data: imageBytes, fileName: "chat.jpg")
        #expect(result.sections.first?.text == "Description de l'image :\nUn chat noir.")
    }

    @Test("Vision échoue et pas de description : l'erreur de Vision remonte")
    func recognizerFailureWithoutDescription() async {
        let extractor = AttachmentTextExtractor(
            imageRecognizer: FailingRecognizer(),
            imageDescriber: FakeDescriber(outcome: .failed, delay: nil)
        )
        await #expect(throws: AttachmentExtractionError.invalidImage) {
            try await extractor.extractImage(data: imageBytes, fileName: "x.jpg")
        }
    }

    @Test("Description puis texte reconnu, chacun sous son libellé")
    func descriptionAndText() async throws {
        let result = try await extractor(recognized: "Menu du jour\nSoupe", outcome: .described("Une ardoise de restaurant."))
            .extractImage(data: imageBytes, fileName: "menu.png")
        #expect(result.sections.first?.text == """
        Description de l'image :
        Une ardoise de restaurant.

        Texte de l'image :
        Menu du jour
        Soupe
        """)
    }

    @Test("Apple Intelligence indisponible : le texte reconnu seul, comme avant", arguments: [
        ImageUnderstandingUnavailability.deviceNotEligible, .appleIntelligenceNotEnabled, .modelNotReady,
    ])
    func unavailableKeepsRecognizedText(reason: ImageUnderstandingUnavailability) async throws {
        let result = try await extractor(recognized: "Rendez-vous à 14 h", outcome: .unavailable(reason))
            .extractImage(data: imageBytes, fileName: "capture.png")
        #expect(result.sections.first?.text == "Rendez-vous à 14 h")
    }

    @Test("Ni texte ni description : un message qui dit quoi faire, selon la raison", arguments: [
        (ImageDescriptionOutcome.unavailable(.deviceNotEligible), AttachmentExtractionError.noTextInImage),
        (.unavailable(.appleIntelligenceNotEnabled), .noTextInImageAppleIntelligenceOff),
        (.unavailable(.modelNotReady), .noTextInImageModelNotReady),
        (.failed, .imageNotUnderstood),
        (.described("   "), .imageNotUnderstood),
    ])
    func noContentExplainsWhy(outcome: ImageDescriptionOutcome, expected: AttachmentExtractionError) async {
        await #expect(throws: expected) {
            try await extractor(recognized: " \n ", outcome: outcome).extractImage(data: imageBytes, fileName: "paysage.jpg")
        }
    }

    @Test("Échec ou délai dépassé du modèle : repli sur le texte reconnu")
    func failureFallsBackToText() async throws {
        let result = try await extractor(recognized: "Facture n° 42", outcome: .failed)
            .extractImage(data: imageBytes, fileName: "facture.png")
        #expect(result.sections.first?.text == "Facture n° 42")
    }

    @Test("La borne de caractères garde la description, devant un long texte reconnu")
    func limitKeepsDescriptionFirst() async throws {
        let longText = Array(repeating: "mot", count: 500).joined(separator: " ")
        let result = try await extractor(recognized: longText, outcome: .described("Une page de livre."))
            .extractImage(data: imageBytes, fileName: "page.jpg", characterLimit: 80)
        let text = try #require(result.sections.first?.text)
        #expect(text.hasPrefix("Description de l'image :\nUne page de livre."))
        #expect(result.isTruncated)
    }

    @Test("Pièce jointe retirée pendant la description : annulation, jamais une erreur d'image")
    func cancellationPropagates() async {
        let slow = extractor(recognized: "texte", outcome: .described("jamais rendu"), delay: .seconds(30))
        let task = Task { try await slow.extractImage(data: imageBytes, fileName: "lente.png") }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("Chaque nouveau message existe, sans reprendre de donnée du fichier")
    func newMessagesExist() {
        let errors: [AttachmentExtractionError] = [
            .noTextInImage, .noTextInImageAppleIntelligenceOff, .noTextInImageModelNotReady, .imageNotUnderstood,
        ]
        let messages = errors.map(\.userFacingMessage)
        #expect(messages.allSatisfy { !$0.isEmpty })
        #expect(Set(messages).count == errors.count)
    }
}

// MARK: - Règles pures

@Suite("Images comprises — règles")
struct ImageUnderstandingRulesTests {
    @Test("Assemblage : rien du tout donne une chaîne vide")
    func composeEmpty() {
        #expect(ImageAttachmentText.compose(description: nil, recognizedText: "").isEmpty)
        #expect(ImageAttachmentText.compose(description: "", recognizedText: "").isEmpty)
    }

    @Test("Disponibilité du modèle traduite en raison", arguments: [
        (SystemLanguageModel.Availability.available, true, ImageUnderstandingUnavailability?.none),
        (.available, false, .deviceNotEligible),
        (.unavailable(.deviceNotEligible), true, .deviceNotEligible),
        (.unavailable(.appleIntelligenceNotEnabled), true, .appleIntelligenceNotEnabled),
        (.unavailable(.modelNotReady), true, .modelNotReady),
    ])
    func mapsAvailability(
        availability: SystemLanguageModel.Availability,
        supportsVision: Bool,
        expected: ImageUnderstandingUnavailability?
    ) {
        #expect(AppleIntelligenceImageDescriber.unavailability(availability, supportsVision: supportsVision) == expected)
    }

    @Test("La description est demandée dans la langue de l'interface", arguments: [
        (LegalLanguage.french, "en français"), (.english, "en anglais"), (.spanish, "en espagnol"),
    ])
    func instructionsNameLanguage(language: LegalLanguage, expected: String) {
        #expect(AppleIntelligenceImageDescriber.instructions(for: language).contains(expected))
    }

    @Test("Des octets qui ne sont pas une image ne se décodent pas")
    func garbageDoesNotDecode() {
        #expect(AppleIntelligenceImageDescriber.decodedImage(from: Data("pas une image".utf8)) == nil)
    }
}

// MARK: - Délai

@Suite("Images comprises — délai")
struct ImageDescriptionDeadlineTests {
    @Test("Opération rapide : son résultat")
    func fastOperationWins() async throws {
        let value = try await ImageDescriptionDeadline.run(timeout: .seconds(10)) { "fini" }
        #expect(value == "fini")
    }

    @Test("Opération trop lente : nil, et l'opération est annulée")
    func slowOperationTimesOut() async throws {
        let value = try await ImageDescriptionDeadline.run(timeout: .milliseconds(20)) { () async throws -> String in
            try await Task.sleep(for: .seconds(30))
            return "trop tard"
        }
        #expect(value == nil)
    }

    @Test("Erreur de l'opération : relancée telle quelle")
    func operationErrorIsRethrown() async {
        await #expect(throws: AttachmentExtractionError.invalidImage) {
            _ = try await ImageDescriptionDeadline.run(timeout: .seconds(10)) { () async throws -> String in
                throw AttachmentExtractionError.invalidImage
            }
        }
    }

    @Test("Annulée de l'extérieur : CancellationError, pas un délai dépassé")
    func externalCancellationThrows() async {
        let task = Task {
            try await ImageDescriptionDeadline.run(timeout: .seconds(30)) { () async throws -> String in
                try await Task.sleep(for: .seconds(30))
                return "jamais"
            }
        }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
