//
//  LocalizationCatalogTests.swift
//  TrivaTests
//
//  Chantier 2.6 (traduction), mission T2. Lit les 8 catalogues `.xcstrings` du dépôt (JSON pur, chemin
//  déduit de `#filePath`) et vérifie leur cohérence : chaque texte à traduire a une version anglaise et
//  espagnole, les espaces réservés sont ceux du français, « Triva » n'est jamais traduit, chaque phrase Siri
//  garde `${applicationName}`, aucune clé « stale ». Mission LÉGAL (2026-12-02) : les textes légaux sont
//  traduits eux aussi, après relecture ; ils passent donc par les mêmes vérifications que les autres.
//  Revue R (2026-12-03) : les types partagés sont dans `LocalizationCatalogSupport.swift`, les tests des
//  vérificateurs dans `LocalizationCheckerTests.swift`.
//

import Testing
import Foundation

@Suite("Catalogues : traductions anglaise et espagnole")
struct LocalizationCatalogTests {

    /// Au plus ce nombre de lignes d'écart dans un message d'échec (le reste est compté).
    private static let maxListedProblems = 15
    private static let frenchNonBreakingSpaces: [Character] = ["\u{00A0}", "\u{202F}"]
    private static let applicationName = "${applicationName}"
    private static let appName = "Triva"

    private static func report(_ problems: [String]) -> Comment {
        let listed = problems.prefix(maxListedProblems).joined(separator: "\n")
        let more = problems.count > maxListedProblems ? "\n… et \(problems.count - maxListedProblems) autres." : ""
        return Comment(rawValue: "\(problems.count) écart(s) :\n\(listed)\(more)")
    }

    @Test("Le catalogue se lit et contient des clés", arguments: CatalogFile.allCases)
    func catalogIsReadable(file: CatalogFile) throws {
        let entries = try CatalogReader.entries(of: file)
        #expect(!entries.isEmpty, "Aucune clé dans \(file.rawValue).")
    }

    @Test("Chaque clé à traduire a une version anglaise et espagnole non vide", arguments: CatalogFile.allCases)
    func everyKeyHasEnglishAndSpanish(file: CatalogFile) throws {
        var problems: [String] = []
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            for language in CatalogEntry.targetLanguages {
                let values = entry.values[language] ?? []
                let valid = values.count == entry.french.count && values.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if !valid { problems.append("[\(language)] « \(entry.key) »") }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Les espaces réservés de chaque traduction sont ceux du français", arguments: CatalogFile.allCases)
    func placeholdersMatchFrench(file: CatalogFile) throws {
        var problems: [String] = []
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            for language in CatalogEntry.targetLanguages {
                guard let values = entry.values[language], values.count == entry.french.count else { continue }
                for (source, target) in zip(entry.french, values) {
                    if let problem = PlaceholderChecker.problem(source: source, target: target) {
                        problems.append("[\(language)] « \(entry.key) » : \(problem)")
                    }
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("« Triva » n'est jamais traduit", arguments: CatalogFile.allCases)
    func appNameIsNeverTranslated(file: CatalogFile) throws {
        var problems: [String] = []
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            for language in CatalogEntry.targetLanguages {
                guard let values = entry.values[language], values.count == entry.french.count else { continue }
                for (source, target) in zip(entry.french, values) where source.contains(Self.appName) && !target.contains(Self.appName) {
                    problems.append("[\(language)] « \(entry.key) »")
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Le français source est explicite (translated) : sans lui, fr.lproj serait vide et un Français verrait l'anglais",
          arguments: [CatalogFile.triva, .shared, .widgets, .share, .appShortcuts])
    func frenchSourceIsExplicit(file: CatalogFile) throws {
        var problems: [String] = []
        var checked = 0
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            checked += 1
            if entry.frenchState != "translated" { problems.append("« \(entry.key) » : français absent ou pas « translated »") }
            // Xcode numérote parfois les espaces réservés du français (`%1$@ %2$@` pour la clé `%@ %@`) : même texte.
            let unnumbered = { (text: String) in text.replacingOccurrences(of: #"%\d+\$"#, with: "%", options: .regularExpression) }
            if file != .appShortcuts, let french = entry.values["fr"], french.map(unnumbered) != [unnumbered(entry.key)] {
                problems.append("« \(entry.key) » : le français explicite diffère de la clé")
            }
        }
        #expect(checked > 0, "Le test ne vérifie rien.")
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("La langue de développement du projet est l'anglais : repli d'une langue non gérée (Info.plist compilé : CFBundleDevelopmentRegion)")
    func developmentRegionIsEnglish() throws {
        let region = Bundle.main.developmentLocalization
        #expect(region == "en", "Région de développement : \(region ?? "aucune") ; une langue non gérée (de) afficherait cette langue.")
    }

    @Test("Aucun nom propre, guillemet ni mot perdu, aucun mot français resté", arguments: CatalogFile.allCases)
    func noLostWordsOrNames(file: CatalogFile) throws {
        var problems: [String] = []
        var checked = 0
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            for language in CatalogEntry.targetLanguages {
                guard let values = entry.values[language], values.count == entry.french.count else { continue }
                for (source, target) in zip(entry.french, values) {
                    checked += 1
                    for issue in ProperNounChecker.problems(french: source, translation: target, language: language) {
                        problems.append("[\(language)] « \(entry.key) » : \(issue)")
                    }
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
        #expect(checked > 0, "Le test ne vérifie rien.")
    }

    @Test("Aucune traduction ne contient d'espace insécable français", arguments: CatalogFile.allCases)
    func noFrenchNonBreakingSpace(file: CatalogFile) throws {
        var problems: [String] = []
        for entry in try CatalogReader.entries(of: file) {
            for language in CatalogEntry.targetLanguages {
                let hasSpace = (entry.values[language] ?? []).contains { value in value.contains { Self.frenchNonBreakingSpaces.contains($0) } }
                if hasSpace { problems.append("[\(language)] « \(entry.key) »") }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Une clé « ne pas traduire » n'a que des traductions égales à la source", arguments: CatalogFile.allCases)
    func untranslatedKeysStayEqualToSource(file: CatalogFile) throws {
        var problems: [String] = []
        for entry in try CatalogReader.entries(of: file) where !entry.shouldTranslate {
            for language in CatalogEntry.targetLanguages {
                if let values = entry.values[language], values != entry.french {
                    problems.append("[\(language)] « \(entry.key) »")
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Aucune clé n'est « stale »", arguments: CatalogFile.allCases)
    func noStaleKey(file: CatalogFile) throws {
        let stale = try CatalogReader.entries(of: file).filter(\.isStale).map { "« \($0.key) »" }
        #expect(stale.isEmpty, Self.report(stale))
    }

    @Test("Toute clé « LÉGAL — » a une version anglaise et espagnole complète")
    func legalKeysAreTranslatedInBothLanguages() throws {
        var legalCount = 0
        var problems: [String] = []
        for file in CatalogFile.allCases {
            for entry in try CatalogReader.entries(of: file) where entry.isLegal {
                legalCount += 1
                for language in CatalogEntry.targetLanguages {
                    let values = entry.values[language] ?? []
                    let complete = values.count == entry.french.count
                        && values.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                    if !complete { problems.append("[\(language)] « \(entry.key) »") }
                }
            }
        }
        #expect(legalCount > 0, "Aucune clé « LÉGAL — » trouvée : le test ne prouverait rien.")
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Le lexique de Ben est respecté (modèle, Réglages, Trousseau, moteur), clés légales comprises", arguments: CatalogFile.allCases)
    func lexiconIsRespected(file: CatalogFile) throws {
        var problems: [String] = []
        var checked = 0
        for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
            let french = entry.french.joined(separator: "\n")
            for language in CatalogEntry.targetLanguages {
                let translation = (entry.values[language] ?? []).joined(separator: "\n")
                for issue in LexiconChecker.problems(french: french, translation: translation, language: language) {
                    problems.append("[\(language)] « \(entry.key) » : \(issue)")
                }
            }
            if LexiconChecker.rules.contains(where: { french.range(of: $0.french, options: [.regularExpression, .caseInsensitive]) != nil }) {
                checked += 1
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
        if file == .triva { #expect(checked > 50, "Le test ne vérifie presque rien (\(checked) clés avec un mot du lexique).") }
    }

    @Test("Chaque phrase Siri garde ${applicationName}, dans les deux langues, une valeur par phrase")
    func siriPhrasesKeepApplicationName() throws {
        let entries = try CatalogReader.entries(of: .appShortcuts)
        #expect(!entries.isEmpty)
        var problems: [String] = []
        for entry in entries {
            for (index, source) in entry.french.enumerated() where !source.contains(Self.applicationName) {
                problems.append("[fr] « \(entry.key) » phrase \(index + 1) sans \(Self.applicationName)")
            }
            for language in CatalogEntry.targetLanguages {
                let values = entry.values[language] ?? []
                if values.count != entry.french.count {
                    problems.append("[\(language)] « \(entry.key) » : \(values.count) phrase(s) au lieu de \(entry.french.count)")
                }
                for (index, value) in values.enumerated() where !value.contains(Self.applicationName) {
                    problems.append("[\(language)] « \(entry.key) » phrase \(index + 1) sans \(Self.applicationName)")
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }

    @Test("Un même texte français a la même traduction dans tous les catalogues")
    func sameKeySameTranslationAcrossCatalogs() throws {
        var seen: [String: (file: CatalogFile, values: [String: [String]])] = [:]
        var problems: [String] = []
        for file in CatalogFile.allCases {
            for entry in try CatalogReader.entries(of: file) where entry.needsTranslation {
                guard let first = seen[entry.key] else {
                    seen[entry.key] = (file, entry.values)
                    continue
                }
                for language in CatalogEntry.targetLanguages where first.values[language] != entry.values[language] {
                    problems.append("[\(language)] « \(entry.key) » : \(first.file.rawValue) et \(file.rawValue) diffèrent")
                }
            }
        }
        #expect(problems.isEmpty, Self.report(problems))
    }
}

// MARK: - Le catalogue compilé est bien dans l'app

/// Trois clés témoins cherchées dans le bundle de l'app (`LocalizedStringResource` + `.locale`, doc Apple) et comparées
/// à ce que dit le catalogue JSON : prouve que les catalogues sont compilés dans les produits, sans figer le texte
/// de DeepL (une relecture humaine de Ben ne casse pas ce test).
@Suite("Catalogues : clés témoins dans le bundle")
struct LocalizationBundleWitnessTests {

    private static let languages = ["en", "es"]

    private static func expected(_ key: String, in file: CatalogFile, language: String) throws -> String {
        let entry = try #require(try CatalogReader.entries(of: file).first { $0.key == key }, "Clé absente du catalogue : \(key)")
        return try #require(entry.values[language]?.first, "Pas de traduction \(language) pour \(key)")
    }

    @Test("Texte de la table Localizable : « Annuler »", arguments: languages)
    func localizableWitness(language: String) throws {
        let resource = LocalizedStringResource("Annuler", defaultValue: "Annuler", locale: Locale(identifier: language), comment: "Témoin de test")
        let wanted = try Self.expected("Annuler", in: .triva, language: language)
        #expect(String(localized: resource) == wanted)
        #expect(wanted != "Annuler", "La traduction ne doit pas être le français.")
    }

    @Test("Texte de la table Shared : « Réflexion… »", arguments: languages)
    func sharedWitness(language: String) throws {
        let resource = LocalizedStringResource("Réflexion…", defaultValue: "Réflexion…", table: "Shared", locale: Locale(identifier: language), comment: "Témoin de test")
        let wanted = try Self.expected("Réflexion…", in: .shared, language: language)
        #expect(String(localized: resource) == wanted)
    }

    @Test("Texte avec espace réservé : « Lecture de %lld sources »", arguments: languages)
    func placeholderWitness(language: String) throws {
        let resource = LocalizedStringResource("Lecture de \(3) sources", locale: Locale(identifier: language), comment: "Témoin de test")
        let wanted = try Self.expected("Lecture de %lld sources", in: .triva, language: language)
        #expect(String(localized: resource) == wanted.replacingOccurrences(of: "%lld", with: "3"))
    }
}
