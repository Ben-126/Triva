//
//  CalculationWidgetPresentationTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 02/10/2026.
//

import Testing
import Foundation
@testable import Triva

// Suites NON isolées, volontairement : `CalculationWidgetPresentation` est
// `nonisolated` et ne prend que des `String` (voir sa documentation dans
// `CalculationWidgetView.swift`) — les appeler de façon synchrone depuis un
// contexte non isolé prouve à la compilation qu'elle reste utilisable hors du
// main actor. Seule la suite qui passe par `CalculationWidgetService` (isolé
// au main actor par défaut) porte `@MainActor`.

// MARK: - Expression typographiée

@Suite("CalculationWidgetPresentation — expression typographiée")
struct CalculationWidgetPresentationExpressionTests {
    /// Langue explicite (§3.2 du chantier 2.6) : ces tests ne dépendent plus de la langue du Mac.
    private let french = Locale(identifier: "fr_FR")

    @Test(
        "Chaque symbole ASCII devient son glyphe typographique, rien d'autre",
        arguments: [
            ("15% * 240", "15\u{00A0}% \u{00D7} 240"),
            ("2**10", "2^10"),
            ("10 / 4", "10 \u{00F7} 4"),
            ("1.5 - 2", "1,5 \u{2212} 2"),
            ("SQRT (16)", "\u{221A}(16)"),
            ("sqrt(16)+2**10", "\u{221A}(16)+2^10"),
            ("1e-3 * 2", "1e\u{2212}3 \u{00D7} 2"),
        ]
    )
    func typographicSubstitutions(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.displayExpression(expression, locale: french) == expected)
    }

    /// Une même expression doit s'afficher pareil quel que soit le moteur
    /// (Apple Intelligence, MLX, BYOK) qui l'a écrite.
    @Test(
        "Les synonymes Unicode acceptés par l'évaluateur s'affichent pareil",
        arguments: [
            ("2\u{00B7}3\u{22C5}4", "2\u{00D7}3\u{00D7}4"),
            ("8\u{2215}2", "8\u{00F7}2"),
            ("5\u{2013}3\u{2014}1", "5\u{2212}3\u{2212}1"),
        ]
    )
    func unicodeSynonyms(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.displayExpression(expression, locale: french) == expected)
    }

    @Test("Exactement une espace insécable avant %", arguments: ["15%", "15 %", "15\u{00A0}\u{00A0}%"])
    func percentSpacing(expression: String) {
        #expect(CalculationWidgetPresentation.displayExpression(expression, locale: french) == "15\u{00A0}%")
    }

    @Test("Blancs multiples et retours à la ligne ramenés à une espace")
    func whitespaceIsCollapsed() {
        #expect(CalculationWidgetPresentation.displayExpression("  2  +\n 3 ", locale: french) == "2 + 3")
    }

    @Test("Expression vide : chaîne vide, la vue masque alors la ligne")
    func emptyExpression() {
        #expect(CalculationWidgetPresentation.displayExpression("", locale: french).isEmpty)
    }
}

// MARK: - Résultat

@Suite("CalculationWidgetPresentation — résultat affiché")
struct CalculationWidgetPresentationResultTests {
    /// Langue explicite (§3.2 du chantier 2.6) : ces tests ne dépendent plus de la langue du Mac.
    private let french = Locale(identifier: "fr_FR")

    @Test("Le séparateur de milliers devient sécable, rien d'autre ne change")
    func groupingSeparatorBecomesBreakable() {
        #expect(CalculationWidgetPresentation.displayResult("1\u{202F}500\u{202F}000,25", locale: french) == "1\u{2009}500\u{2009}000,25")
        #expect(CalculationWidgetPresentation.displayResult("-1,5", locale: french) == "-1,5")
        #expect(CalculationWidgetPresentation.displayResult("1,152921505e18", locale: french) == "1,152921505e18")
    }
}

// MARK: - VoiceOver

@Suite("CalculationWidgetPresentation — VoiceOver")
struct CalculationWidgetPresentationAccessibilityTests {
    /// Langue explicite (§3.2 du chantier 2.6) : ces tests ne dépendent plus de la langue du Mac.
    private let french = Locale(identifier: "fr_FR")

    @Test(
        "Chaque symbole est lu en toutes lettres",
        arguments: [
            ("15% * 240", "15 pour cent fois 240"),
            ("10 / 4 - 1", "10 divisé par 4 moins 1"),
            ("2 * (3 + 4)", "2 fois parenthèse ouvrante 3 plus 4 parenthèse fermante"),
            ("2**10", "2 puissance 10"),
        ]
    )
    func symbolsAreSpoken(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenExpression(expression, locale: french) == expected)
    }

    @Test(
        "Racine d'un nombre simple : lue sans les parenthèses",
        arguments: [
            ("sqrt(16) + 2", "racine carrée de 16 plus 2"),
            ("sqrt(2.25)", "racine carrée de 2,25"),
        ]
    )
    func simpleRootWithoutParentheses(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenExpression(expression, locale: french) == expected)
    }

    /// « racine carrée de 16 pour cent » s'entendrait √(16 %) alors que
    /// l'expression vaut √(16) % : les parenthèses doivent rester prononcées.
    @Test(
        "Racine suivie de % ou ^ : parenthèses gardées",
        arguments: [
            ("sqrt(16)%", "racine carrée de parenthèse ouvrante 16 parenthèse fermante pour cent"),
            ("sqrt(16)^2", "racine carrée de parenthèse ouvrante 16 parenthèse fermante puissance 2"),
        ]
    )
    func rootFollowedByPostfixKeepsParentheses(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenExpression(expression, locale: french) == expected)
    }

    @Test(
        "Exposant scientifique lu « fois 10 puissance »",
        arguments: [
            ("1.5e-3 * 2", "1,5 fois 10 puissance moins 3 fois 2"),
            ("1E+3", "1 fois 10 puissance 3"),
        ]
    )
    func scientificExponentIsSpoken(expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenExpression(expression, locale: french) == expected)
    }

    /// L'espace fine insécable U+202F (séparateur de milliers) n'est PAS
    /// remplacée : une espace ordinaire ferait entendre trois nombres.
    @Test(
        "Résultat : signe lu, milliers préservés",
        arguments: [
            ("-1,5", "moins 1,5"),
            ("1,152921505e18", "1,152921505 fois 10 puissance 18"),
            ("1\u{202F}500\u{202F}000", "1\u{202F}500\u{202F}000"),
        ]
    )
    func resultIsSpoken(formattedResult: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenResult(formattedResult, locale: french) == expected)
    }

    @Test("Libellé de carte, avec et sans expression")
    func cardLabel() {
        #expect(
            CalculationWidgetPresentation.accessibilityLabel(expression: "15% * 240", formattedResult: "36", locale: french)
                == "Calcul. 15 pour cent fois 240 égale 36."
        )
        #expect(
            CalculationWidgetPresentation.accessibilityLabel(expression: "", formattedResult: "36", locale: french)
                == "Calcul. Résultat 36."
        )
    }
}

// MARK: - Accord avec le vrai service

@MainActor
@Suite("CalculationWidgetPresentation — accord avec CalculationWidgetService")
struct CalculationWidgetPresentationServiceAgreementTests {
    /// Langue explicite (§3.2 du chantier 2.6) : ces tests ne dépendent plus de la langue du Mac.
    private let french = Locale(identifier: "fr_FR")

    /// Ce test fige un détail d'ICU, À REBOURS de `CalculationWidgetServiceTests`
    /// qui l'évite volontairement : ici le caractère n'est pas un détail,
    /// `displayResult` (coupure entre groupes de chiffres) et `spokenText`
    /// (milliers préservés pour VoiceOver) en dépendent. Si une mise à jour
    /// d'ICU change le séparateur, ce test DOIT échouer pour le signaler —
    /// sinon un résultat à 15 chiffres redeviendrait insécable sans bruit.
    @Test("Le formateur fr_FR sépare les milliers par le caractère que la vue remplace")
    func formatterUsesTheGroupingSeparatorTheViewReplaces() throws {
        let formatted = try #require(CalculationResultFormatter.format(1_500_000, locale: french))
        let separator = "\u{202F}"
        #expect(formatted.contains(separator))
        #expect(!CalculationWidgetPresentation.displayResult(formatted, locale: french).contains(separator))
    }

    @Test("Bout en bout : « 15% * 240 » s'affiche et se lit correctement")
    func percentEndToEnd() throws {
        let data = try #require(CalculationWidgetService.makeResult(forExpression: "15% * 240")?.data)
        #expect(CalculationWidgetPresentation.displayExpression(data.expression, locale: french) == "15\u{00A0}% \u{00D7} 240")
        #expect(
            CalculationWidgetPresentation.accessibilityLabel(expression: data.expression, formattedResult: data.formattedResult, locale: french)
                == "Calcul. 15 pour cent fois 240 égale 36."
        )
    }

    @Test("Résultat négatif du formateur : lu « moins »")
    func negativeResultIsSpoken() throws {
        let data = try #require(CalculationWidgetService.makeResult(forExpression: "(2.5 - 7) / 3")?.data)
        #expect(CalculationWidgetPresentation.spokenResult(data.formattedResult, locale: french) == "moins 1,5")
    }

    @Test("Notation scientifique du formateur : lue « fois 10 puissance »")
    func scientificResultIsSpoken() throws {
        let data = try #require(CalculationWidgetService.makeResult(forExpression: "2^60")?.data)
        #expect(CalculationWidgetPresentation.spokenResult(data.formattedResult, locale: french) == "1,152921505 fois 10 puissance 18")
    }
}

// MARK: - Langue de l'app (chantier 2.6)

/// Le point décimal et le séparateur de milliers suivent la langue, comme `CalculationResultFormatter` : un
/// « 1,5 » ne doit pas s'afficher à côté d'un « 1.5 » en anglais. Le reste (symboles × ÷ − √, mots lus par
/// VoiceOver, espace avant %) est inchangé : voir le rapport de la mission RX pour l'espace avant %.
@Suite("CalculationWidgetPresentation — langue de l'app")
struct CalculationWidgetPresentationLocaleTests {
    private let french = Locale(identifier: "fr_FR")
    private let english = Locale(identifier: "en_US")
    private let spanish = Locale(identifier: "es_ES")

    @Test(
        "Expression : le point décimal est celui de la langue",
        arguments: [
            ("fr_FR", "1.5 * 4", "1,5 \u{00D7} 4"),
            ("es_ES", "1.5 * 4", "1,5 \u{00D7} 4"),
            ("en_US", "1.5 * 4", "1.5 \u{00D7} 4"),
            ("en_US", "(2.5 - 7) / 3", "(2.5 \u{2212} 7) \u{00F7} 3"),
            ("en_US", "1e-3 * 2.25", "1e\u{2212}3 \u{00D7} 2.25"),
        ]
    )
    func decimalPointInExpression(identifier: String, expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.displayExpression(expression, locale: Locale(identifier: identifier)) == expected)
    }

    @Test("Résultat : le séparateur de milliers du français devient sécable, ceux de l'anglais et de l'espagnol ne bougent pas")
    func groupingInResult() {
        #expect(CalculationWidgetPresentation.displayResult("1\u{202F}500\u{202F}000,25", locale: french) == "1\u{2009}500\u{2009}000,25")
        #expect(CalculationWidgetPresentation.displayResult("1,500,000.25", locale: english) == "1,500,000.25")
        #expect(CalculationWidgetPresentation.displayResult("1.500.000,25", locale: spanish) == "1.500.000,25")
    }

    @Test("Résultat anglais : un résultat formaté par le vrai formateur reste intact")
    func englishFormattedResultIsUntouched() throws {
        let formatted = try #require(CalculationResultFormatter.format(1_234_567.5, locale: english))
        #expect(formatted == "1,234,567.5")
        #expect(CalculationWidgetPresentation.displayResult(formatted, locale: english) == formatted)
    }

    /// Sans cela, « sqrt(2.25) » en anglais serait lu avec ses parenthèses (la racine simple ne reconnaissait que la virgule).
    @Test(
        "VoiceOver : la racine d'un décimal et l'exposant se lisent dans la langue",
        arguments: [
            ("fr_FR", "sqrt(2.25)", "racine carrée de 2,25"),
            ("en_US", "sqrt(2.25)", "racine carrée de 2.25"),
            ("en_US", "sqrt(16) + 2", "racine carrée de 16 plus 2"),
            ("en_US", "1.5e-3 * 2", "1.5 fois 10 puissance moins 3 fois 2"),
            ("es_ES", "1.5e-3 * 2", "1,5 fois 10 puissance moins 3 fois 2"),
        ]
    )
    func spokenExpressionFollowsTheLanguage(identifier: String, expression: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenExpression(expression, locale: Locale(identifier: identifier)) == expected)
    }

    @Test(
        "VoiceOver : un résultat formaté dans la langue se lit sans perdre ses séparateurs",
        arguments: [
            ("en_US", "-1.5", "moins 1.5"),
            ("en_US", "1.152921505e18", "1.152921505 fois 10 puissance 18"),
            ("en_US", "1,500,000", "1,500,000"),
            ("es_ES", "1.500.000,5", "1.500.000,5"),
            ("fr_FR", "1\u{202F}500\u{202F}000", "1\u{202F}500\u{202F}000"),
        ]
    )
    func spokenResultFollowsTheLanguage(identifier: String, formattedResult: String, expected: String) {
        #expect(CalculationWidgetPresentation.spokenResult(formattedResult, locale: Locale(identifier: identifier)) == expected)
    }

    @Test("Libellé de carte en anglais : le point décimal est gardé")
    func englishCardLabel() {
        #expect(
            CalculationWidgetPresentation.accessibilityLabel(expression: "1.5 * 4", formattedResult: "6", locale: english)
                == "Calcul. 1.5 fois 4 égale 6."
        )
    }

    /// Le point faible du couplage : la vue lit ses séparateurs dans la `Locale`, le formateur dans le
    /// `NumberFormatter`. Si ICU change l'un sans l'autre, ce test le dit.
    @Test(
        "Accord avec le formateur : le séparateur décimal affiché est celui que le formateur écrit",
        arguments: ["fr_FR", "en_US", "es_ES"]
    )
    func decimalSeparatorMatchesTheFormatter(identifier: String) throws {
        let locale = Locale(identifier: identifier)
        let formatted = try #require(CalculationResultFormatter.format(2.5, locale: locale))
        let separator = try #require(locale.decimalSeparator)
        #expect(formatted == "2\(separator)5")
        let displayed = CalculationWidgetPresentation.displayExpression("2.5", locale: locale)
        #expect(displayed == formatted)
    }
}
