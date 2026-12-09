//
//  ImageClassifier.swift
//  Triva
//
//  Étiquettes de classification d'une image jointe (Vision, EN LOCAL), données au descripteur d'Apple Intelligence
//  comme indices. Photo d'un döner + « C'est quoi ? » (iPhone, 09/12) : la description partait sur un détail (« La
//  broche est soutenue par un manche ») au lieu de dire ce qu'est le plat. Les étiquettes de Vision (taxonomie
//  anglaise d'environ un millier de catégories) aident le modèle à nommer le sujet principal ; elles peuvent être
//  fausses, d'où « à vérifier sur l'image » dans la demande.
//  API vérifiée dans la doc Apple (« Classifying images for categorization and search ») : `ClassifyImageRequest`,
//  `ClassificationObservation.hasMinimumRecall(_:forPrecision:)`.
//

import Foundation
import Vision

/// Point d'injection de la classification (tests sans Vision, comme `ImageTextRecognizing`).
nonisolated protocol ImageClassifying: Sendable {
    /// Étiquettes probables, de la plus sûre à la moins sûre. Liste vide si rien de sûr ou si l'image est illisible :
    /// ce ne sont que des indices, leur absence ne doit jamais empêcher la description. Ne lève que
    /// `CancellationError`.
    func classify(imageData data: Data) async throws -> [String]
}

/// Implémentation réelle : `ClassifyImageRequest` (framework Vision, API Swift d'iOS/macOS 18+).
///
/// `@concurrent` : la classification est un vrai calcul (réseau de neurones), jamais sur le main actor.
nonisolated struct VisionImageClassifier: ImageClassifying {
    /// Filtre « haute précision » de la doc Apple : on préfère peu d'étiquettes justes à beaucoup de fausses, qui
    /// tireraient la description vers un objet absent. Valeurs de produit, à ajuster ici.
    static let minimumRecall: Float = 0.01
    static let requiredPrecision: Float = 0.9
    /// Quelques étiquettes suffisent : au-delà, la demande s'allonge sans aider.
    static let maximumLabelCount = 5

    @concurrent
    func classify(imageData data: Data) async throws -> [String] {
        try Task.checkCancellation()
        let observations: [ClassificationObservation]
        do {
            observations = try await ClassifyImageRequest().perform(on: data)
        } catch {
            // Même conversion que la reconnaissance de texte (annulation de Vision ≠ `CancellationError`).
            if VisionImageTextRecognizer.failure(for: error, isTaskCancelled: Task.isCancelled) is CancellationError {
                throw CancellationError()
            }
            // Échec voulu silencieux pour l'utilisateur : sans indice, la description se fait comme avant le 09/12.
            return []
        }
        try Task.checkCancellation()
        let candidates = observations
            .filter { $0.hasMinimumRecall(Self.minimumRecall, forPrecision: Self.requiredPrecision) }
            .map { (identifier: $0.identifier, confidence: $0.confidence) }
        return Self.labels(from: candidates)
    }

    /// Étiquettes lisibles : triées par confiance décroissante, « street_food » → « street food », sans doublon ni
    /// vide, au plus `maximumLabelCount`. Pure, testée.
    static func labels(from candidates: [(identifier: String, confidence: Float)]) -> [String] {
        var seen: Set<String> = []
        return candidates
            .sorted { $0.confidence > $1.confidence }
            .map { $0.identifier.replacing("_", with: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .prefix(maximumLabelCount)
            .map { $0 }
    }
}
