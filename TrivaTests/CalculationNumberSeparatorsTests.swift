//
//  CalculationNumberSeparatorsTests.swift
//  TrivaTests
//
//  Chantier 2.6, mission D2 : le widget calculatrice accepte en saisie la virgule ET le point décimaux quand
//  cela n'est pas ambigu (« 1,5 », « 1.234,5 », « 1,234.5 »), refuse ce qui l'est (« 1,500 » : 1,5 en français,
//  1 500 en anglais), et suit la langue de l'app pour l'affichage (locale explicite : fr, en, es).
//

import Foundation
import Testing
@testable import Triva

// MARK: - Normalisation des séparateurs (logique pure)

// Suite non isolée : `CalculationNumberSeparators` est `nonisolated`.
struct CalculationNumberSeparatorsTests {
    @Test(
        "Chaque nombre est réécrit avec le point pour seul séparateur décimal et sans milliers",
        arguments: [
            ("1,5", "1.5"),
            ("0,125", "0.125"),
            ("1234,567", "1234.567"),
            ("12,5 * 4,25", "12.5 * 4.25"),
            ("1,234,567", "1234567"),
            ("1,234.5", "1234.5"),
            ("1.234,5", "1234.5"),
            ("1,234,567.89", "1234567.89"),
            ("1.234.567,89", "1234567.89"),
            ("sqrt(2,25)", "sqrt(2.25)"),
            ("1,5e3", "1.5e3"),
            ("-3,5 + (2,5)", "-3.5 + (2.5)"),
            // Sans virgule : rien ne change (le point seul reste toujours un séparateur décimal).
            ("1.5 + 2", "1.5 + 2"),
            ("3.141", "3.141"),
            ("1.234", "1.234"),
            ("15% * 240", "15% * 240"),
            ("1.2.3", "1.2.3"),
            ("", ""),
        ]
    )
    func canonicalizes(input: String, expected: String) throws {
        #expect(try CalculationNumberSeparators.canonicalize(input) == expected)
    }

    @Test(
        "Un séparateur ambigu est refusé : un widget absent vaut mieux qu'un résultat faux d'un facteur 1000",
        arguments: ["1,500", "999,999", "12,345 + 1", "2 * 1,000"]
    )
    func refusesAmbiguousSeparators(input: String) {
        #expect(throws: CalculationExpressionError.self) { try CalculationNumberSeparators.canonicalize(input) }
        do {
            _ = try CalculationNumberSeparators.canonicalize(input)
        } catch let error as CalculationExpressionError {
            if case .ambiguousSeparator = error { return }
            Issue.record("Erreur inattendue : \(error)")
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }

    @Test(
        "Une virgule mal placée ou un groupement invalide est refusé",
        arguments: ["1,", ",5", "1, 5", "1 ,5", "1,,5", "1,23,456", "01,234,567", "1.2,3", "1,234.5,6", "1,2,3", ",", "1,234,56"]
    )
    func refusesMalformedSeparators(input: String) {
        #expect(throws: CalculationExpressionError.self) { try CalculationNumberSeparators.canonicalize(input) }
    }

    @Test(
        "Une même expression ne mélange pas deux lectures d'un même séparateur",
        arguments: ["1,234.5 + 2,5", "1,234,567 + 2,5", "1.234,5 + 2.5", "2,5 + 1,234,567"]
    )
    func refusesInconsistentRoles(input: String) {
        #expect(throws: CalculationExpressionError.self) { try CalculationNumberSeparators.canonicalize(input) }
    }

    @Test(
        "Deux lectures décimales différentes d'une même expression restent acceptées",
        arguments: [("1,5 + 2.5", "1.5 + 2.5"), ("1.234,5 + 1.234,5", "1234.5 + 1234.5")]
    )
    func acceptsConsistentRoles(input: String, expected: String) throws {
        #expect(try CalculationNumberSeparators.canonicalize(input) == expected)
    }
}

// MARK: - Dans l'évaluateur

struct CalculationCommaEvaluationTests {
    @Test(
        "L'évaluateur lit la virgule décimale",
        arguments: [
            ("1,5 * 4", 6.0),
            ("0,1 + 0,2", 0.30000000000000004),
            ("15,5% * 200", 31.0),
            ("sqrt(2,25)", 1.5),
            ("1,234,567 + 1", 1_234_568.0),
            ("1.234,5 + 1", 1_235.5),
            ("1,234.5 + 1", 1_235.5),
            ("1,5e3", 1_500.0),
        ]
    )
    func evaluatesCommas(expression: String, expected: Double) throws {
        #expect(try CalculationExpressionEvaluator.evaluate(expression) == expected)
    }

    @Test("« 1,500 » reste refusé, avec son motif")
    func ambiguousCommaIsRefused() {
        #expect(throws: CalculationExpressionError.ambiguousSeparator("1,500")) {
            try CalculationExpressionEvaluator.evaluate("1,500 + 1")
        }
    }

    @Test("Une virgule hors d'un nombre reste refusée")
    func strayCommaIsRefused() {
        #expect(throws: CalculationExpressionError.self) { try CalculationExpressionEvaluator.evaluate("2 , 3") }
        #expect(throws: CalculationExpressionError.self) { try CalculationExpressionEvaluator.evaluate("(1, 2)") }
    }

    @Test("La virgule n'entre pas dans la liste blanche : elle est consommée par la normalisation des nombres")
    func commaIsStillNotAWhitelistedSymbol() {
        #expect(!CalculationExpressionEvaluator.isAllowed(","))
    }
}

// MARK: - Dans le service, selon la langue de l'app

@MainActor
struct CalculationWidgetLocaleTests {
    private let french = Locale(identifier: "fr_FR")
    private let english = Locale(identifier: "en_US")
    private let spanish = Locale(identifier: "es_ES")

    @Test("« 1,5 * 4 » donne 6 dans toutes les langues", arguments: ["fr_FR", "en_US", "es_ES"])
    func commaInputGivesTheSameValue(identifier: String) throws {
        let result = try #require(CalculationWidgetService.makeResult(forExpression: "1,5 * 4", locale: Locale(identifier: identifier)))
        #expect(result.data.result == 6)
        #expect(result.data.formattedResult == "6")
    }

    @Test("Le résultat suit la langue : virgule en français et en espagnol, point en anglais")
    func resultFollowsTheLanguage() throws {
        let inFrench = try #require(CalculationWidgetService.makeResult(forExpression: "1.5 + 1", locale: french))
        let inSpanish = try #require(CalculationWidgetService.makeResult(forExpression: "1.5 + 1", locale: spanish))
        let inEnglish = try #require(CalculationWidgetService.makeResult(forExpression: "1.5 + 1", locale: english))
        #expect(inFrench.data.formattedResult == "2,5")
        #expect(inSpanish.data.formattedResult == "2,5")
        #expect(inEnglish.data.formattedResult == "2.5")
    }

    @Test("Entrée à la française, sortie à l'anglaise : « 1,5 + 1 » donne 2.5 en anglais")
    func commaInputEnglishOutput() throws {
        let result = try #require(CalculationWidgetService.makeResult(forExpression: "1,5 + 1", locale: english))
        #expect(result.data.formattedResult == "2.5")
    }

    /// L'espagnol ne groupe pas les nombres à 4 chiffres (« 1235,5 », règle d'ICU) : on teste donc à partir de 5 chiffres.
    @Test("Les milliers sont groupés selon la langue, quelle que soit l'écriture de l'entrée")
    func groupingFollowsTheLanguage() throws {
        let inEnglish = try #require(CalculationWidgetService.makeResult(forExpression: "12.345,5 + 1", locale: english))
        let inSpanish = try #require(CalculationWidgetService.makeResult(forExpression: "12,345.5 + 1", locale: spanish))
        let inFrench = try #require(CalculationWidgetService.makeResult(forExpression: "1,234,567 + 1", locale: french))
        #expect(inEnglish.data.formattedResult == "12,346.5")
        #expect(inSpanish.data.formattedResult == "12.346,5")
        #expect(inFrench.data.formattedResult.filter(\.isNumber) == "1234568")
        #expect(!inFrench.data.formattedResult.contains(",") && !inFrench.data.formattedResult.contains("."))
    }

    /// La carte remplace chaque point de l'expression par le séparateur de la langue : si l'expression
    /// conservée gardait une virgule ou un séparateur de milliers, la carte afficherait « 1,5 » à côté de
    /// « 6 » en anglais, ou « 1,234,5 » en français. L'expression conservée est donc écrite avec le point seul.
    @Test("L'expression conservée n'a que le point : seule la forme des séparateurs change")
    func keepsACanonicalExpression() throws {
        let sqrt = try #require(CalculationWidgetService.makeResult(forExpression: "  SQRT(2,25)  ", locale: french))
        #expect(sqrt.data.expression == "SQRT(2.25)")
        let grouped = try #require(CalculationWidgetService.makeResult(forExpression: "1,234.5 + 1", locale: french))
        #expect(grouped.data.expression == "1234.5 + 1")
        let untouched = try #require(CalculationWidgetService.makeResult(forExpression: "15% * 240", locale: french))
        #expect(untouched.data.expression == "15% * 240")
    }

    @Test(
        "La carte affiche l'expression et le résultat avec les mêmes séparateurs",
        arguments: [("fr_FR", "1,5 \u{00D7} 4"), ("es_ES", "1,5 \u{00D7} 4"), ("en_US", "1.5 \u{00D7} 4")]
    )
    func cardShowsMatchingSeparators(identifier: String, expectedExpression: String) throws {
        let locale = Locale(identifier: identifier)
        let result = try #require(CalculationWidgetService.makeResult(forExpression: "1,5 * 4", locale: locale))
        #expect(CalculationWidgetPresentation.displayExpression(result.data.expression, locale: locale) == expectedExpression)
    }

    @Test("Un nombre groupé s'affiche sans virgule parasite dans la carte, en français")
    func groupedInputHasNoStraySeparatorOnTheCard() throws {
        let result = try #require(CalculationWidgetService.makeResult(forExpression: "1,234.5 + 1", locale: french))
        #expect(CalculationWidgetPresentation.displayExpression(result.data.expression, locale: french) == "1234,5 + 1")
    }

    @Test("Une expression ambiguë ne produit aucun widget", arguments: ["1,500 + 1", "1, 5", "1,234.5 + 2,5"])
    func ambiguousExpressionsProduceNoWidget(expression: String) {
        for locale in [french, english, spanish] {
            #expect(CalculationWidgetService.makeResult(forExpression: expression, locale: locale) == nil)
        }
    }

    @Test("Sans langue donnée, c'est celle de l'app qui formate")
    func defaultLocaleIsTheAppLocale() {
        let implicit = CalculationWidgetService.makeResult(forExpression: "1,5 + 1")
        let explicit = CalculationWidgetService.makeResult(forExpression: "1,5 + 1", locale: .autoupdatingCurrent)
        #expect(implicit != nil)
        #expect(implicit == explicit)
    }
}
