//
//  AppleIntelligenceImageDescriber.swift
//  Triva
//
//  W31 (V2) : description d'une image jointe par le modèle d'Apple Intelligence SUR L'APPAREIL. L'image ne quitte
//  jamais l'appareil : `SystemLanguageModel` est le modèle local (le cloud privé est `PrivateCloudComputeLanguageModel`,
//  jamais utilisé ici, et `AppleIntelligenceModelRouting` n'est volontairement pas réutilisé).
//

import CoreGraphics
import Foundation
import FoundationModels
import ImageIO

nonisolated struct AppleIntelligenceImageDescriber: ImageDescribing {
    /// Au-delà, la description est abandonnée et Triva se replie sur le texte reconnu. Le premier appel après un
    /// démarrage peut charger le modèle (quelques secondes) ; 30 s laissent de la marge sans faire attendre une
    /// pièce jointe indéfiniment. Valeur de produit, à ajuster ici.
    static let timeout: Duration = .seconds(30)
    /// Côté le plus long de l'image décodée, en pixels. Le framework remet de toute façon l'image à la taille du
    /// modèle ; décoder une photo de 48 millions de pixels en entier coûterait ~200 Mo de mémoire pour rien.
    static let maximumDecodedDimension = 1_536
    /// Quelques phrases suffisent (consignes : 3 à 5 phrases).
    static let maximumResponseTokens = 300
    /// Basse : on veut une description factuelle, pas de la créativité.
    static let temperature = 0.2

    private let model: SystemLanguageModel
    private let language: LegalLanguage
    /// Étiquettes de Vision données comme indices (09/12, photo d'un döner décrite par un détail).
    private let classifier: any ImageClassifying

    init(
        model: SystemLanguageModel = .default,
        language: LegalLanguage = .current,
        classifier: any ImageClassifying = VisionImageClassifier()
    ) {
        self.model = model
        self.language = language
        self.classifier = classifier
    }

    /// `@concurrent` : décodage de l'image et génération sont du vrai calcul, jamais sur le main actor.
    @concurrent
    func describeImage(inImageData data: Data) async throws -> ImageDescriptionOutcome {
        try Task.checkCancellation()
        if let reason = Self.unavailability(model.availability, supportsVision: model.capabilities.contains(.vision)) {
            return .unavailable(reason)
        }
        guard let image = Self.decodedImage(from: data) else { return .failed }
        // Classification d'abord (bien plus rapide que la génération) : ses étiquettes entrent dans la demande.
        let prompt = Self.prompt(labelHints: try await classifier.classify(imageData: data))

        let session = LanguageModelSession(model: model, instructions: Self.instructions(for: language))
        let options = GenerationOptions(temperature: Self.temperature, maximumResponseTokens: Self.maximumResponseTokens)
        let response: String?
        do {
            response = try await ImageDescriptionDeadline.run(timeout: Self.timeout) {
                try await session.respond(options: options) {
                    prompt
                    Attachment(image)
                }.content
            }
        } catch {
            // Garde-fous, refus, langue, contexte… : repli sur le texte reconnu. Seule l'annulation remonte.
            if Task.isCancelled { throw CancellationError() }
            return .failed
        }
        try Task.checkCancellation()
        let description = response?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return description.isEmpty ? .failed : .described(description)
    }

    // MARK: - Règles pures (testées)

    /// `nil` si le modèle peut décrire une image.
    static func unavailability(
        _ availability: SystemLanguageModel.Availability,
        supportsVision: Bool
    ) -> ImageUnderstandingUnavailability? {
        switch availability {
        case .available:
            return supportsVision ? nil : .deviceNotEligible
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled):
            return .appleIntelligenceNotEnabled
        case .unavailable(.modelNotReady):
            return .modelNotReady
        @unknown default:
            return .deviceNotEligible
        }
    }

    // i18n: consignes et demande lues par le modèle, jamais affichées (en français comme `PromptTemplates`) ; seule
    // la langue de la description suit l'interface.
    static let basePrompt = "Décris cette image."

    /// La demande, suivie des étiquettes de Vision quand il y en a. Présentées comme des indices à vérifier : la
    /// taxonomie de Vision peut se tromper, et le modèle voit l'image. Pure, testée.
    static func prompt(labelHints: [String]) -> String {
        guard !labelHints.isEmpty else { return basePrompt }
        return """
            \(basePrompt)
            Indices d'une classification automatique (en anglais, du plus probable au moins probable, à vérifier \
            sur l'image, à ignorer s'ils ne correspondent pas) : \(labelHints.joined(separator: ", ")).
            """
    }

    static func instructions(for language: LegalLanguage) -> String {
        """
        Tu décris une image jointe par l'utilisateur, pour qu'un autre assistant puisse répondre à ses questions \
        sans la voir. Commence par une phrase qui dit ce qu'est le sujet principal de l'image, avec le nom courant \
        le plus précis que tu reconnais (par exemple le nom d'un plat, d'un animal, d'une plante, d'un objet, d'un \
        monument ou d'un lieu) ; si tu n'es pas sûr, dis ce que cela semble être. Décris ensuite de façon courte et \
        factuelle ce que l'on voit : la scène, les autres objets et êtres présents, les détails utiles, et résume le \
        texte visible s'il y en a. Trois à cinq phrases en tout, sans liste ni introduction. N'invente rien. \
        N'identifie jamais une personne et ne fais aucune supposition sur son \
        identité. Rédige la description en \(languageName(language)).
        """
    }

    static func languageName(_ language: LegalLanguage) -> String {
        switch language {
        case .french: "français"
        case .english: "anglais"
        case .spanish: "espagnol"
        }
    }

    /// Image décodée, redressée selon son orientation EXIF (sans cela, une photo d'iPhone arrive couchée) et
    /// réduite à `maximumDecodedDimension`. `nil` si les octets ne sont pas une image.
    static func decodedImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumDecodedDimension,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
