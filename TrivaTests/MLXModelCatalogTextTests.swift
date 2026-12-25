//
//  MLXModelCatalogTextTests.swift
//  TrivaTests
//
//  Chantier 2.6 (mission RX) : les textes du catalogue MLX passent par `MLXModelCatalogText` (littéraux traduisibles).
//  Ces tests prouvent que le français affiché est exactement celui de `Resources/mlx-models.json`.
//

import Foundation
import Testing
@testable import Triva

@MainActor
@Suite("MLXModelCatalogText — textes traduisibles du catalogue")
struct MLXModelCatalogTextTests {
    /// Le catalogue tel que le JSON l'écrit, sans passer par `load` (donc sans la traduction).
    private static func rawCatalog() throws -> [MLXModelCatalogEntry] {
        let url = try #require(Bundle.main.url(forResource: "mlx-models", withExtension: "json"))
        return try MLXModelCatalog.parse(Data(contentsOf: url))
    }

    /// Un identifiant par cas : un modèle ajouté au JSON sans entrée dans `MLXModelCatalogText` fait échouer ce test.
    /// Lu en JSON brut (sans `MLXModelCatalogEntry`, isolé au main actor) pour servir d'`arguments`.
    private nonisolated static func rawIDs() -> [String] {
        guard let url = Bundle.main.url(forResource: "mlx-models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = root["models"] as? [[String: Any]] else { return [] }
        return models.compactMap { $0["id"] as? String }
    }

    @Test("Le catalogue du bundle a bien 7 modèles (sinon les cas ci-dessous ne prouvent rien)")
    func realCatalogIsNotEmpty() throws {
        #expect(try Self.rawCatalog().count == 7)
        #expect(Self.rawIDs().count == 7)
    }

    @Test("Chaque modèle du JSON a ses textes, identiques au français du JSON", arguments: rawIDs())
    func frenchTextsMatchTheJSON(id: String) throws {
        let raw = try #require(try Self.rawCatalog().first { $0.id == id })
        let texts = try #require(MLXModelCatalogText.texts(forModelID: id))
        #expect(texts.summary == raw.summary)
        #expect(texts.strengths == raw.strengths)
        #expect(texts.tradeoffs == raw.tradeoffs)
        #expect(!texts.summary.isEmpty && !texts.strengths.isEmpty && !texts.tradeoffs.isEmpty)
    }

    @Test("load() rend le même catalogue que le JSON : le français affiché ne change pas")
    func loadedCatalogEqualsTheJSONInFrench() throws {
        let raw = try Self.rawCatalog()
        let loaded = try MLXModelCatalog.load()
        #expect(loaded == raw)
    }

    @Test("Identifiant inconnu : aucun texte, et l'entrée reste telle quelle")
    func unknownIDKeepsTheJSONTexts() throws {
        let json = #"""
        {"models": [{"id": "inconnu", "displayName": "Inconnu", "huggingFaceRepo": "x/y", "revision": "main", "registryKey": null,
          "license": "MIT", "downloadSizeBytes": 1, "recommendedGPUWorkingSetBytes": 2, "capabilityScore": 1,
          "supportsThinkingMode": false, "isMixtureOfExperts": false, "isAdvancedOnly": false,
          "summary": "Texte du JSON", "strengths": ["a"], "tradeoffs": ["b"]}]}
        """#
        let entry = try #require(try MLXModelCatalog.parse(Data(json.utf8)).first)
        #expect(MLXModelCatalogText.texts(forModelID: "inconnu") == nil)
        #expect(MLXModelCatalogText.localized(entry) == entry)
    }

    @Test("Seuls les textes changent : nom, tailles, score et drapeaux restent ceux du JSON", arguments: rawIDs())
    func onlyTheTextsAreReplaced(id: String) throws {
        let raw = try #require(try Self.rawCatalog().first { $0.id == id })
        let localized = MLXModelCatalogText.localized(raw)
        #expect(localized.displayName == raw.displayName)
        #expect(localized.huggingFaceRepo == raw.huggingFaceRepo && localized.registryKey == raw.registryKey)
        #expect(localized.downloadSizeBytes == raw.downloadSizeBytes)
        #expect(localized.recommendedGPUWorkingSetBytes == raw.recommendedGPUWorkingSetBytes)
        #expect(localized.capabilityScore == raw.capabilityScore && localized.isAdvancedOnly == raw.isAdvancedOnly)
        #expect(localized.supportsThinkingMode == raw.supportsThinkingMode && localized.isMixtureOfExperts == raw.isMixtureOfExperts)
    }
}
