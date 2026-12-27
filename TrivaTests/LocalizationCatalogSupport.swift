//
//  LocalizationCatalogSupport.swift
//  TrivaTests
//
//  Chantier 2.6 (traduction). Outils partagés par les tests des catalogues (`LocalizationCatalogTests.swift`)
//  et par les tests des vérificateurs (`LocalizationCheckerTests.swift`) : liste des 8 catalogues `.xcstrings`,
//  lecture JSON (chemin déduit de `#filePath`), vérificateurs d'espaces réservés, de lexique et de noms propres.
//  Revue R (2026-12-03) : extrait de `LocalizationCatalogTests.swift` (681 lignes) sans changer aucun test.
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
    /// État de l'entrée française (`translated` quand le français source est explicite).
    let frenchState: String?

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
        let frenchPart = (localizations["fr"]?["stringUnit"] ?? localizations["fr"]?["stringSet"]) as? [String: Any]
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
            values: values,
            frenchState: frenchPart?["state"] as? String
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

// MARK: - Noms propres et mots perdus (QA 2.6)

/// Détecte ce que DeepL a pu faire perdre ou laisser : un nom propre ou un espace réservé manquant, un guillemet
/// ouvrant disparu (`No favorites match %@.”`), des mots français restés dans la traduction (`de`, `du`, `pour`…).
nonisolated enum ProperNounChecker {
    /// Noms propres et sigles qui ne se traduisent jamais.
    static let names = ["Apple Intelligence", "SearXNG", "Brave", "Tavily", "Linkup", "MLX", "BYOK", "Triva"]
    /// Mots français qui n'existent pas dans la langue cible (les mots communs aux deux langues, « de » en espagnol, en sont exclus).
    static let frenchLeftovers: [String: Set<String>] = [
        "en": ["de", "du", "des", "le", "la", "les", "un", "une", "et", "pour", "avec", "sur", "dans", "est", "sont",
               "sans", "cette", "vos", "votre", "ton", "tes", "mais", "où", "qui", "aux"],
        "es": ["du", "des", "les", "une", "et", "pour", "avec", "dans", "sur", "sont", "sans", "cette", "vos", "votre",
               "ton", "tes", "mais", "où", "qui", "aux"],
    ]
    private static let openingQuotes: Set<Character> = ["«", "“", "\""]

    private static func count(_ name: String, in text: String) -> Int {
        let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: name) + "(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func words(in text: String) -> [String] {
        let withoutPlaceholders = text.replacingOccurrences(of: #"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDiuUxXoOfeEgGcCsSpaA%]|\$\{[A-Za-z]+\}"#, with: " ", options: .regularExpression)
        return withoutPlaceholders.split(whereSeparator: { !$0.isLetter && $0 != "’" && $0 != "'" }).map { $0.lowercased() }
    }

    static func problems(french: String, translation: String, language: String) -> [String] {
        var found: [String] = []
        for name in names where count(name, in: french) != count(name, in: translation) {
            found.append("« \(name) » : \(count(name, in: french)) dans le français, \(count(name, in: translation)) dans la traduction")
        }
        let opening = { (text: String) in text.filter { openingQuotes.contains($0) }.count }
        if opening(french) > opening(translation) { found.append("guillemet ouvrant perdu") }
        if translation.filter({ $0 == "“" }).count != translation.filter({ $0 == "”" }).count
            || translation.filter({ $0 == "«" }).count != translation.filter({ $0 == "»" }).count {
            found.append("guillemets déséquilibrés")
        }
        let leftovers = Set(words(in: translation)).intersection(frenchLeftovers[language] ?? [])
        if !leftovers.isEmpty { found.append("mots français restés : " + leftovers.sorted().joined(separator: ", ")) }
        return found
    }
}
