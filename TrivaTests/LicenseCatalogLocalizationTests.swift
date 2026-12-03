//
//  LicenseCatalogLocalizationTests.swift
//  TrivaTests
//
//  Chantier 2.6 (mission TEXTES, 2026-12-03) : l'écran « Licences et attributions » ne doit plus afficher
//  le français de `licences-app.json` (notes, règles, attributions, versions…) quand l'app est en anglais
//  ou en espagnol. Chaque texte libre du JSON passe par le catalogue `Localizable` (clé = texte français,
//  commentaire « LÉGAL — »).
//

import Foundation
import Testing
@testable import Triva

/// Repère un texte resté en français (mots outils et vocabulaire du fichier des licences).
/// Ne sert qu'à juger un texte SOURCE (français ou neutre : noms, versions, copyrights).
nonisolated enum FrenchTextDetector {
    private static let accents = CharacterSet(charactersIn: "àâçéèêëîïôûùüÿœæÀÂÇÉÈÊËÎÏÔÛÙÜŸŒÆ")
    private static let words: Set<String> = [
        "dans", "par", "pas", "avec", "branche", "de", "des", "du", "la", "le", "les", "et", "ou", "pour",
        "sur", "une", "un", "seul", "seulement", "est", "sont", "aucune", "aucun", "flux", "licence", "ni",
        "ne", "n'est", "l'app", "l'attribution", "lien", "lu", "lus", "librement", "tels", "quels", "tel",
        "quel", "sans", "interdit", "interdiction", "ouvertes", "scientifiques",
    ]

    static func looksFrench(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: accents.contains) { return true }
        let tokens = text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
        return tokens.contains(where: words.contains)
    }
}

@Suite("Licences : textes libres traduits")
struct LicenseCatalogLocalizationTests {
    private static let languages = ["en", "es"]

    /// Fichier minimal : un exemplaire de chaque champ affiché.
    private static let fixture = Data("""
    {
      "app": { "name": "Triva", "license": "MIT", "copyright": "Copyright (c) 2026 Ben" },
      "dependencies": [ {
        "id": "dep", "name": "Dep (embarqué dans Hôte)", "version": "révision abc (branche)",
        "license": "MIT", "copyright": "Copyright Dep (en-têtes)", "url": "https://example.com/dep",
        "licenseText": "TEXTE", "embedded": true, "note": "Note de dépendance."
      } ],
      "models": [ { "id": "mod", "name": "Modèle", "license": "Apache-2.0", "copyright": "Copyright Mod",
                    "note": "Note de modèle." } ],
      "dataSources": [ { "id": "src", "name": "Wikipédia", "use": "Usage FR", "license": "CC-BY-4.0",
                         "attribution": "Attribution FR", "note": "Note de source." } ],
      "discoverFeeds": [ { "id": "feed", "name": "Flux", "rule": "Règle FR." } ],
      "licenseTexts": {}
    }
    """.utf8)

    @Test("Chaque texte libre du fichier passe par la traduction ; licences, liens et textes de licence non")
    func freeTextsGoThroughTheLocalizer() throws {
        let catalog = try LicenseCatalog.parse(data: Self.fixture) { "<\($0)>" }
        let dep = try #require(catalog.allEntries.first { $0.id == "dep" })
        #expect(dep.name == "<Dep (embarqué dans Hôte)>")
        #expect(dep.summary == "MIT · <révision abc (branche)>")
        #expect(dep.copyright == "<Copyright Dep (en-têtes)>")
        #expect(dep.notes == ["<Note de dépendance.>"])
        #expect(dep.licenseText == "TEXTE")
        #expect(dep.links.map(\.url.absoluteString) == ["https://example.com/dep"])

        let model = try #require(catalog.allEntries.first { $0.id == "mod" })
        #expect(model.summary == "Apache-2.0")
        #expect(model.notes == ["<Note de modèle.>"])

        let source = try #require(catalog.allEntries.first { $0.id == "src" })
        #expect(source.name == "<Wikipédia>")
        #expect(source.notes.first == "<Attribution FR>")
        #expect(source.notes.contains { $0.contains("<Usage FR>") })
        #expect(source.notes.last == "<Note de source.>")

        let feed = try #require(catalog.allEntries.first { $0.id == "feed" })
        #expect(feed.notes == ["<Règle FR.>"])
    }

    @Test("Le fichier réel, rendu en anglais et en espagnol, ne laisse aucun texte libre en français", arguments: languages)
    func noFrenchLeftInRealFile(language: String) throws {
        let table = try Self.translations(language: language)
        let data = try #require(try Self.realFileData())
        var checked = 0
        var untranslated: [String] = []
        _ = try LicenseCatalog.parse(data: data) { french in
            checked += 1
            let value = table[french] ?? french
            if FrenchTextDetector.looksFrench(french), value == french { untranslated.append(french) }
            return value
        }
        #expect(checked > 60, "Trop peu de textes vus : \(checked)")
        #expect(untranslated.isEmpty, "Sans traduction \(language) au catalogue : \(untranslated)")
    }

    @Test("Les clés des licences sont des textes légaux relus (état translated) en anglais et en espagnol")
    func licenseKeysAreReviewedLegalTexts() throws {
        let entries = try CatalogReader.entries(of: .triva)
        let licenseKeys = entries.filter { $0.comment.hasPrefix(Self.licenseCommentPrefix) }
        #expect(licenseKeys.count > 30, "Clés des licences trouvées : \(licenseKeys.count)")
        let states = try Self.states()
        for entry in licenseKeys {
            for language in Self.languages {
                #expect(states[entry.key]?[language] == "translated", "\(language) « \(entry.key) »")
            }
        }
    }

    @Test("L'app compilée trouve la traduction d'une note du fichier (clé manuelle embarquée)", arguments: languages)
    func compiledBundleWitness(language: String) throws {
        let key = "Conversion MLX 4 bits par mlx-community ; téléchargé à la demande depuis Hugging Face, pas inclus dans l'app."
        let wanted = try #require(try Self.translations(language: language)[key])
        let found = Bundle.main.localizedString(forKey: key, value: nil, table: nil, localizations: [Locale.Language(identifier: language)])
        #expect(found == wanted)
        #expect(found != key)
    }

    // MARK: - Lecture

    /// Début du commentaire des clés ajoutées pour ce fichier.
    static let licenseCommentPrefix = "LÉGAL — Écran des licences (licences-app.json"

    private static func realFileData() throws -> Data? {
        let url = CatalogFile.repositoryRoot.appending(path: "Triva/Resources/licences-app.json")
        return try Data(contentsOf: url)
    }

    private static func translations(language: String) throws -> [String: String] {
        var table: [String: String] = [:]
        for entry in try CatalogReader.entries(of: .triva) {
            if let value = entry.values[language]?.first, !value.isEmpty { table[entry.key] = value }
        }
        return table
    }

    /// États par clé et par langue (`CatalogEntry` ne garde que l'état français).
    private static func states() throws -> [String: [String: String]] {
        let data = try Data(contentsOf: CatalogFile.triva.url)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        var result: [String: [String: String]] = [:]
        for (key, body) in strings {
            let localizations = body["localizations"] as? [String: [String: Any]] ?? [:]
            for (language, localization) in localizations {
                if let state = (localization["stringUnit"] as? [String: Any])?["state"] as? String {
                    result[key, default: [:]][language] = state
                }
            }
        }
        return result
    }
}
