//
//  LocalizationCatalogTests.swift
//  TrivaTests
//
//  Chantier 2.6 (traduction), mission T2. Lit les 8 catalogues `.xcstrings` du dépôt (JSON pur, chemin
//  déduit de `#filePath`) et vérifie leur cohérence : chaque texte à traduire a une version anglaise et
//  espagnole, les espaces réservés sont ceux du français, « Triva » n'est jamais traduit, chaque phrase Siri
//  garde `${applicationName}`, aucune clé « stale ». Mission LÉGAL (2026-12-02) : les textes légaux sont
//  traduits eux aussi, après relecture ; ils passent donc par les mêmes vérifications que les autres.
//

import Testing
import Foundation

// MARK: - Les 8 catalogues

nonisolated enum CatalogFile: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case triva = "Triva/Localizable.xcstrings"
    case appShortcuts = "Triva/AppShortcuts.xcstrings"
    case infoPlist = "Triva/InfoPlist.xcstrings"
    case servicesMenu = "Triva/ServicesMenu.xcstrings"
    case shared = "TrivaShared/Shared.xcstrings"
    case widgets = "TrivaWidgets/Localizable.xcstrings"
    case share = "TrivaShare/Localizable.xcstrings"
    case shareInfoPlist = "TrivaShare/InfoPlist.xcstrings"

    var testDescription: String { rawValue }

    /// Racine du dépôt : ce fichier est dans `TrivaTests/`.
    static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    var url: URL { Self.repositoryRoot.appending(path: rawValue) }
}

// MARK: - Lecture d'un catalogue

nonisolated struct CatalogEntry: Sendable {
    /// Langues à traduire (le français est la langue source).
    static let targetLanguages = ["en", "es"]
    /// Début du commentaire des textes juridiques (traduction relue à part, mission LÉGAL ; traduits comme les autres).
    static let legalPrefix = "LÉGAL —"

    let key: String
    let comment: String
    let isStale: Bool
    let shouldTranslate: Bool
    /// Valeurs par langue : une seule pour un texte simple, plusieurs pour un `stringSet` (phrases Siri).
    let values: [String: [String]]

    var isLegal: Bool { comment.hasPrefix(Self.legalPrefix) }
    var french: [String] { values["fr"] ?? [key] }
    var needsTranslation: Bool { shouldTranslate && !isStale }
}

nonisolated enum CatalogLoadError: Error, CustomStringConvertible {
    case unreadable(String, String)
    case malformed(String)

    var description: String {
        switch self {
        case let .unreadable(path, reason): "Catalogue illisible : \(path) (\(reason))"
        case let .malformed(path): "Catalogue mal formé : \(path)"
        }
    }
}

nonisolated enum CatalogReader {
    static func entries(of file: CatalogFile) throws -> [CatalogEntry] {
        let data: Data
        do { data = try Data(contentsOf: file.url) } catch {
            throw CatalogLoadError.unreadable(file.rawValue, error.localizedDescription)
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = root["strings"] as? [String: [String: Any]] else {
            throw CatalogLoadError.malformed(file.rawValue)
        }
        return strings.map { key, body in entry(key: key, body: body) }.sorted { $0.key < $1.key }
    }

    private static func entry(key: String, body: [String: Any]) -> CatalogEntry {
        var values: [String: [String]] = [:]
        let localizations = body["localizations"] as? [String: [String: Any]] ?? [:]
        for (language, localization) in localizations {
            if let unit = localization["stringUnit"] as? [String: Any], let value = unit["value"] as? String {
                values[language] = [value]
            } else if let set = localization["stringSet"] as? [String: Any], let list = set["values"] as? [String] {
                values[language] = list
            }
        }
        return CatalogEntry(
            key: key,
            comment: body["comment"] as? String ?? "",
            isStale: (body["extractionState"] as? String) == "stale",
            shouldTranslate: body["shouldTranslate"] as? Bool ?? true,
            values: values
        )
    }
}

// MARK: - Espaces réservés

nonisolated struct PlaceholderToken: Hashable, Comparable, Sendable {
    /// Position de l'argument (`1` pour `%1$@`), `0` pour les éléments qui ne sont pas des arguments.
    let position: Int
    /// `@`, `lld`, `%` (pour `%%`) ou `${applicationName}`.
    let kind: String

    static func < (lhs: Self, rhs: Self) -> Bool { (lhs.position, lhs.kind) < (rhs.position, rhs.kind) }
}

nonisolated enum PlaceholderChecker {
    private static let pattern = #"%(?:(\d+)\$)?[-+0#]*\d*(?:\.\d+)?(hh|h|ll|l|q|z|t|j|L)?([@dDiuUxXoOfeEgGcCsSpaA%])|\$\{[A-Za-z]+\}"#

    /// Les espaces réservés de `text`, dans l'ordre d'apparition. Les arguments sans numéro reçoivent leur
    /// rang (1, 2…) ; `isMixed` dit que des arguments numérotés (`%1$@`) et simples (`%@`) sont mélangés.
    static func tokens(in text: String) -> (tokens: [PlaceholderToken], isMixed: Bool) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return ([], false) }
        let nsText = text as NSString
        var tokens: [PlaceholderToken] = []
        var nextImplicit = 1
        var explicitCount = 0
        var implicitCount = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            let whole = nsText.substring(with: match.range)
            let conversionRange = match.range(at: 3)
            if whole.hasPrefix("${") {
                tokens.append(PlaceholderToken(position: 0, kind: whole))
            } else if nsText.substring(with: conversionRange) == "%" {
                tokens.append(PlaceholderToken(position: 0, kind: "%"))
            } else {
                let lengthRange = match.range(at: 2)
                let length = lengthRange.location == NSNotFound ? "" : nsText.substring(with: lengthRange)
                let kind = length + nsText.substring(with: conversionRange)
                let positionRange = match.range(at: 1)
                if positionRange.location == NSNotFound {
                    tokens.append(PlaceholderToken(position: nextImplicit, kind: kind))
                    nextImplicit += 1
                    implicitCount += 1
                } else {
                    tokens.append(PlaceholderToken(position: Int(nsText.substring(with: positionRange)) ?? 0, kind: kind))
                    explicitCount += 1
                }
            }
        }
        return (tokens, explicitCount > 0 && implicitCount > 0)
    }

    /// `nil` si la traduction a les mêmes espaces réservés que la source ; sinon, la description de l'écart.
    static func problem(source: String, target: String) -> String? {
        let src = tokens(in: source)
        let dst = tokens(in: target)
        if dst.isMixed { return "arguments numérotés et non numérotés mélangés" }
        if src.tokens.sorted() != dst.tokens.sorted() {
            return "espaces réservés différents : source \(describe(src.tokens)), traduction \(describe(dst.tokens))"
        }
        return nil
    }

    private static func describe(_ tokens: [PlaceholderToken]) -> String {
        let text = tokens.sorted().map { $0.position == 0 ? $0.kind : "\($0.position):\($0.kind)" }
        return text.isEmpty ? "aucun" : text.joined(separator: " ")
    }
}

// MARK: - Tests du vérificateur d'espaces réservés (logique pure)

@Suite("Catalogues : vérificateur d'espaces réservés")
struct PlaceholderCheckerTests {

    @Test("Mêmes espaces réservés, même ordre : aucun écart")
    func identicalPlaceholders() {
        #expect(PlaceholderChecker.problem(source: "Lecture de %lld sources", target: "Reading %lld sources") == nil)
        #expect(PlaceholderChecker.problem(source: "%@ : %@", target: "%@: %@") == nil)
    }

    @Test("Une version numérotée équivaut à la version simple")
    func positionalEqualsPlain() {
        #expect(PlaceholderChecker.problem(source: "%@ a refusé (erreur %lld)", target: "%1$@ rejected (error %2$lld)") == nil)
    }

    @Test("Les arguments peuvent changer d'ordre s'ils sont numérotés")
    func reorderedPositional() {
        #expect(PlaceholderChecker.problem(source: "%@ a lu %lld pages", target: "%2$lld pages were read by %1$@") == nil)
    }

    @Test("Des arguments qui changent d'ordre sans numéro sont refusés")
    func reorderedWithoutNumbers() {
        #expect(PlaceholderChecker.problem(source: "%@ a lu %lld pages", target: "%lld pages by %@") != nil)
    }

    @Test("Un espace réservé manquant est refusé")
    func missingPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Erreur : %@", target: "Error") != nil)
    }

    @Test("Un espace réservé en trop est refusé")
    func extraPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Erreur", target: "Error %@") != nil)
    }

    @Test("Un type d'argument différent est refusé")
    func differentKind() {
        #expect(PlaceholderChecker.problem(source: "%lld sources", target: "%@ sources") != nil)
        #expect(PlaceholderChecker.problem(source: "%@ sources", target: "%1$lld sources") != nil)
    }

    @Test("Le nombre de %% doit être conservé")
    func percentSigns() {
        #expect(PlaceholderChecker.problem(source: "%lld %%", target: "%lld%%") == nil)
        #expect(PlaceholderChecker.problem(source: "%lld %%", target: "%lld") != nil)
    }

    @Test("${applicationName} doit être conservé")
    func applicationName() {
        #expect(PlaceholderChecker.problem(source: "Demande à ${applicationName}", target: "Ask ${applicationName}") == nil)
        #expect(PlaceholderChecker.problem(source: "Demande à ${applicationName}", target: "Ask Triva") != nil)
    }

    @Test("Un mélange d'arguments numérotés et simples est refusé")
    func mixedNumbering() {
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %@") != nil)
    }

    @Test("Un numéro d'argument répété ou manquant est refusé")
    func badPositions() {
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %1$@") != nil)
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %3$@") != nil)
    }

    @Test("Un texte sans espace réservé n'en a pas besoin")
    func noPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Annuler", target: "Cancel") == nil)
        #expect(PlaceholderChecker.problem(source: "100 % sûr", target: "100% sure") == nil)
    }
}

// MARK: - Tests des 8 catalogues du dépôt

// MARK: - Lexique de Ben (03/12)

/// Un terme français et ce que ses traductions doivent (ou ne doivent surtout pas) contenir.
/// Lexique validé par Ben le 03/12 : modèle → model / modelo, Réglages → Settings / Ajustes,
/// Trousseau → Keychain / Llavero, moteur → engine / motor. Les motifs ignorent la casse (« MODÈLE »).
nonisolated struct LexiconRule: Sendable {
    let name: String
    /// Motif du terme dans le texte français.
    let french: String
    /// Par langue : motif obligatoire dans la traduction, motif interdit (faux ami déjà vu : « template »…).
    let required: [String: String]
    let forbidden: [String: String]
}

nonisolated enum LexiconChecker {
    static let rules: [LexiconRule] = [
        LexiconRule(
            name: "modèle",
            french: #"\bmod[èe]les?\b"#,
            required: ["en": #"\bmodels?\b"#, "es": #"\bmodelos?\b"#],
            forbidden: ["en": #"\b(templates?|locales?)\b"#, "es": #"\bplantillas?\b"#]
        ),
        LexiconRule(
            name: "Réglages",
            french: #"\br[ée]glages?\b"#,
            required: ["en": #"\bsettings?\b"#, "es": #"\bajustes?\b"#],
            forbidden: ["en": #"\b(preferences|configuration)\b"#, "es": #"\bconfiguraci[oó]n(es)?\b"#]
        ),
        LexiconRule(
            name: "Trousseau",
            french: #"\btrousseau\b"#,
            required: ["en": #"\bkeychain\b"#, "es": #"\bllavero\b"#],
            forbidden: ["en": #"\b(trousseau|key ?rings?)\b"#, "es": #"\btrousseau\b"#]
        ),
        LexiconRule(
            name: "moteur",
            french: #"\bmoteurs?\b"#,
            required: ["en": #"\bengines?\b"#, "es": #"\bmotor(es)?\b"#],
            forbidden: ["en": #"\b(motors?|moteurs?)\b"#, "es": #"\b(engines?|moteurs?)\b"#]
        ),
    ]

    private static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Écarts d'une traduction avec le lexique ; vide si le français ne contient aucun terme du lexique.
    static func problems(french: String, translation: String, language: String) -> [String] {
        var found: [String] = []
        for rule in rules where matches(rule.french, in: french) {
            if let required = rule.required[language], !matches(required, in: translation) {
                found.append("« \(rule.name) » absent de la traduction")
            }
            if let forbidden = rule.forbidden[language], matches(forbidden, in: translation) {
                found.append("« \(rule.name) » mal traduit (mot interdit)")
            }
        }
        return found
    }
}

@Suite("Catalogues : lexique, vérificateur")
struct LexiconCheckerTests {

    @Test("Les mots du lexique sont acceptés dans les deux langues")
    func lexiconWordsAreAccepted() {
        #expect(LexiconChecker.problems(french: "Choisis un modèle dans les Réglages.", translation: "Choose a model in Settings.", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Choisis un modèle dans les Réglages.", translation: "Elige un modelo en Ajustes.", language: "es").isEmpty)
        #expect(LexiconChecker.problems(french: "Dans le Trousseau, avec ce moteur.", translation: "In the Keychain, with this engine.", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Dans le Trousseau, avec ce moteur.", translation: "En el Llavero, con este motor.", language: "es").isEmpty)
    }

    @Test("« template » et « locale » pour « modèle » sont refusés en anglais", arguments: [
        "Check the template selected in Settings.", "The selected locale is no longer available.",
    ])
    func englishFalseFriends(translation: String) {
        #expect(!LexiconChecker.problems(french: "Vérifie le modèle choisi dans les Réglages.", translation: translation, language: "en").isEmpty)
    }

    @Test("« plantilla » pour « modèle » et « configuración » pour « réglages » sont refusés en espagnol", arguments: [
        "Comprueba la plantilla elegida en Ajustes.", "Compruébala en la configuración de claves.",
    ])
    func spanishFalseFriends(translation: String) {
        let french = "Vérifie le modèle dans les réglages des clés."
        #expect(!LexiconChecker.problems(french: french, translation: translation, language: "es").isEmpty)
    }

    @Test("Un terme absent de la traduction est signalé, quelle que soit la casse")
    func missingTermIsReported() {
        #expect(!LexiconChecker.problems(french: "MODÈLE", translation: "TEMPLATE", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "MODÈLE", translation: "MODEL", language: "en").isEmpty)
        #expect(!LexiconChecker.problems(french: "Ouvrir Réglages", translation: "Abrir", language: "es").isEmpty)
    }

    @Test("« moteur de recherche » se traduit par « search engine » et « motor de búsqueda »")
    func searchEngine() {
        #expect(LexiconChecker.problems(french: "Ton moteur de recherche", translation: "Your search engine", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Ton moteur de recherche", translation: "Tu motor de búsqueda", language: "es").isEmpty)
    }

    @Test("Un texte sans mot du lexique n'a rien à vérifier")
    func unrelatedText() {
        #expect(LexiconChecker.problems(french: "Annuler", translation: "Cancel", language: "en").isEmpty)
    }
}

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
