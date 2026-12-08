//
//  ImageDescriber.swift
//  Triva
//
//  W31 (V2) : Triva comprend les images jointes, pas seulement leur texte. Le modèle d'Apple Intelligence SUR L'APPAREIL
//  (`SystemLanguageModel.default`, jamais le cloud privé ni une clé cloud) décrit l'image ; la description devient du
//  texte de pièce jointe, comme le texte reconnu par Vision. Elle sert donc à tous les moteurs de réponse sans les toucher.
//  API vérifiée dans le SDK 27.2 et l'article « Analyzing images with multimodal prompting » : `Attachment(CGImage)`
//  dans un `Prompt`, capacité `.vision`, mise à l'échelle faite par le framework.
//

import Foundation

/// Pourquoi le modèle sur l'appareil ne peut pas décrire d'image.
nonisolated enum ImageUnderstandingUnavailability: Sendable, Equatable {
    /// Appareil non compatible avec Apple Intelligence, ou modèle sans la capacité de lire les images.
    case deviceNotEligible
    /// Appareil compatible, Apple Intelligence désactivée dans les réglages du système.
    case appleIntelligenceNotEnabled
    /// Apple Intelligence activée, modèle encore en téléchargement ou en préparation.
    case modelNotReady
}

/// Résultat d'une description. Fermé : jamais d'erreur du système recopiée (elle pourrait citer un chemin).
nonisolated enum ImageDescriptionOutcome: Sendable, Equatable {
    case described(String)
    case unavailable(ImageUnderstandingUnavailability)
    /// Le modèle a échoué : garde-fous, refus, délai dépassé, image indécodable, langue non prise en charge…
    case failed
}

/// Point d'injection de la description d'image (tests sans Apple Intelligence, comme `ImageTextRecognizing`).
nonisolated protocol ImageDescribing: Sendable {
    /// Description courte et factuelle de l'image. Ne lève QUE `CancellationError` (tâche annulée) : tout autre
    /// échec est un `.failed`, pour que l'appelant se replie sur le texte reconnu.
    func describeImage(inImageData data: Data) async throws -> ImageDescriptionOutcome
}

/// Texte final d'une pièce jointe image : description d'abord (la borne de caractères la garde même devant un long
/// texte reconnu), puis le texte reconnu. Pure, testée.
nonisolated enum ImageAttachmentText {
    // i18n: libellés lus par le modèle de réponse, jamais affichés (comme les consignes de `PromptTemplates`, en
    // français) : ne pas traduire.
    static let descriptionLabel = "Description de l'image :"
    static let recognizedTextLabel = "Texte de l'image :"

    /// `description` et `recognizedText` déjà rognés. Sans description : le texte reconnu seul, tel qu'avant W31.
    /// Chaîne vide si les deux le sont.
    static func compose(description: String?, recognizedText: String) -> String {
        guard let description, !description.isEmpty else { return recognizedText }
        let described = "\(descriptionLabel)\n\(description)"
        guard !recognizedText.isEmpty else { return described }
        return "\(described)\n\n\(recognizedTextLabel)\n\(recognizedText)"
    }

    /// Erreur à lever quand l'image n'a ni texte reconnu ni description : le message dit ce que l'utilisateur peut
    /// faire, selon la raison exacte.
    static func noContentError(for outcome: ImageDescriptionOutcome) -> AttachmentExtractionError {
        switch outcome {
        case .described, .failed: .imageNotUnderstood
        case .unavailable(.deviceNotEligible): .noTextInImage
        case .unavailable(.appleIntelligenceNotEnabled): .noTextInImageAppleIntelligenceOff
        case .unavailable(.modelNotReady): .noTextInImageModelNotReady
        }
    }
}

/// Course entre une opération et un délai. Pure (sans Apple Intelligence), testée.
nonisolated enum ImageDescriptionDeadline {
    /// Résultat de `operation`, ou `nil` si `timeout` passe d'abord (l'opération est alors annulée). Relance l'erreur
    /// de l'opération. Annulée de l'extérieur : lève `CancellationError`, jamais `nil` (un retrait de pièce jointe
    /// n'est pas un délai dépassé).
    static func run<Value: Sendable>(
        timeout: Duration,
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value? {
        let result = try await withThrowingTaskGroup(of: Value?.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: timeout)
                return nil
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
        try Task.checkCancellation()
        return result
    }
}
