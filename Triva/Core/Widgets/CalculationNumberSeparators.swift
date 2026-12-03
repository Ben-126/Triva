//
//  CalculationNumberSeparators.swift
//  Triva
//
//  Chantier 2.6, mission D2.
//

import Foundation

/// Lecture des séparateurs de nombres d'une expression : le point ET la virgule sont acceptés en saisie
/// quand le sens n'est pas ambigu, et chaque nombre est réécrit avec le point pour seul séparateur décimal,
/// sans séparateur de milliers (« 1.234,5 » devient « 1234.5 »). C'est la seule forme que le tokeniseur lit.
///
/// ## Pourquoi la virgule n'était pas acceptée avant
/// `1,500` vaut 1,5 en français et 1 500 en anglais : se tromper change le résultat d'un facteur 1000.
/// Un widget absent vaut mieux qu'un widget faux. La règle reste donc : **ambigu => refusé**
/// (`CalculationExpressionError.ambiguousSeparator`). Le choix ne dépend PAS de la langue de l'app : une
/// expression vient du modèle ou d'un texte copié, pas du clavier de l'utilisateur, et deux lectures
/// possibles ne se départagent pas par la langue.
///
/// ## Règles (par nombre, une suite de chiffres, de points et de virgules)
/// - Sans virgule : inchangé. Un point seul est TOUJOURS décimal (`1.234` vaut 1,234 ; le prompt de
///   l'extraction l'exige déjà), `1.2.3` reste une erreur du tokeniseur.
/// - Une virgule seule : décimale (`1,5`, `0,125`, `1234,567`), SAUF si elle ressemble à un groupe de
///   milliers : 1 à 3 chiffres sans zéro initial, la virgule, puis exactement 3 chiffres (`1,500`, `12,345`) :
///   ambigu, refusé.
/// - Plusieurs virgules : un séparateur décimal ne se répète pas, ce sont des milliers (`1,234,567`) ; les
///   groupes doivent être réguliers (1 à 3 chiffres puis des groupes de 3), sinon l'écriture est erronée.
/// - Point et virgule ensemble : le DERNIER est le séparateur décimal, l'autre groupe les milliers
///   (`1.234,5`, `1,234.5`) ; le décimal n'apparaît qu'une fois, après les groupes.
/// - Une virgule sans chiffre de chaque côté (`1,`, `,5`, `1, 5`, `1,,5`) est une erreur d'écriture.
/// - Une même expression ne lit pas un même caractère de deux façons (`1,234.5 + 2,5` : la virgule serait
///   des milliers puis des décimales) : refusée.
nonisolated enum CalculationNumberSeparators {
    /// Un groupe de milliers fait exactement 3 chiffres.
    private static let groupSize = 3
    /// Le premier groupe en compte 1 à 3 (« 1,234 », pas « 1234,567 » ni « ,234 »).
    private static let firstGroupDigits = 1...3

    /// Ce qu'un nombre a révélé sur la lecture de ses séparateurs (pour contrôler la cohérence de l'ensemble).
    private struct Roles {
        var decimal: Character?
        var grouping: Character?
    }

    static func canonicalize(_ expression: String) throws -> String {
        var output = ""
        var decimals = Set<Character>()
        var groupings = Set<Character>()
        var index = expression.startIndex
        while index < expression.endIndex {
            guard isNumberCharacter(expression[index]) else {
                output.append(expression[index])
                index = expression.index(after: index)
                continue
            }
            var end = index
            while end < expression.endIndex, isNumberCharacter(expression[end]) {
                end = expression.index(after: end)
            }
            let run = String(expression[index..<end])
            let (text, roles) = try canonicalRun(run)
            if let decimal = roles.decimal {
                guard !groupings.contains(decimal) else { throw CalculationExpressionError.ambiguousSeparator(run) }
                decimals.insert(decimal)
            }
            if let grouping = roles.grouping {
                guard !decimals.contains(grouping) else { throw CalculationExpressionError.ambiguousSeparator(run) }
                groupings.insert(grouping)
            }
            output += text
            index = end
        }
        return output
    }

    // MARK: Un nombre

    private static func isNumberCharacter(_ character: Character) -> Bool {
        (character.isASCII && character.isNumber) || character == "." || character == ","
    }

    private static func isSeparator(_ character: Character) -> Bool {
        character == "." || character == ","
    }

    private static func canonicalRun(_ run: String) throws -> (text: String, roles: Roles) {
        let dotCount = run.filter { $0 == "." }.count
        guard run.contains(",") else {
            // Aucune virgule : rien à réécrire. Un point seul est décimal ; plusieurs points restent une erreur du tokeniseur.
            return (run, Roles(decimal: dotCount == 1 ? "." : nil, grouping: nil))
        }
        let segments = run.split(omittingEmptySubsequences: false, whereSeparator: isSeparator).map(String.init)
        guard segments.allSatisfy({ !$0.isEmpty }) else { throw CalculationExpressionError.malformedNumber(run) }
        return dotCount == 0 ? try commasOnly(run, segments) : try mixed(run, segments)
    }

    /// Virgules seules : une virgule décimale, ou des groupes de milliers.
    private static func commasOnly(_ run: String, _ segments: [String]) throws -> (text: String, roles: Roles) {
        if segments.count == 2 {
            if looksLikeThousands(before: segments[0], after: segments[1]) {
                throw CalculationExpressionError.ambiguousSeparator(run)
            }
            return (segments[0] + "." + segments[1], Roles(decimal: ",", grouping: nil))
        }
        guard isRegularGrouping(segments) else { throw CalculationExpressionError.malformedNumber(run) }
        return (segments.joined(), Roles(decimal: nil, grouping: ","))
    }

    /// Point et virgule : le dernier séparateur est le décimal, l'autre groupe les milliers.
    private static func mixed(_ run: String, _ segments: [String]) throws -> (text: String, roles: Roles) {
        guard let decimal = run.last(where: isSeparator) else { throw CalculationExpressionError.malformedNumber(run) }
        let grouping: Character = decimal == "," ? "." : ","
        let parts = run.split(separator: decimal, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts[1].contains(grouping) else { throw CalculationExpressionError.malformedNumber(run) }
        let groups = parts[0].split(separator: grouping, omittingEmptySubsequences: false).map(String.init)
        guard isRegularGrouping(groups) else { throw CalculationExpressionError.malformedNumber(run) }
        return (groups.joined() + "." + parts[1], Roles(decimal: decimal, grouping: grouping))
    }

    // MARK: Groupes de milliers

    /// « 1,500 » : un groupe de milliers plausible, donc une lecture possible qui n'est pas la décimale.
    private static func looksLikeThousands(before: String, after: String) -> Bool {
        after.count == groupSize && firstGroupDigits.contains(before.count) && !before.hasPrefix("0")
    }

    /// 1 à 3 chiffres sans zéro initial, puis des groupes de 3 (au moins deux groupes).
    private static func isRegularGrouping(_ groups: [String]) -> Bool {
        guard groups.count >= 2, let first = groups.first else { return false }
        return firstGroupDigits.contains(first.count)
            && !first.hasPrefix("0")
            && groups.dropFirst().allSatisfy { $0.count == groupSize }
    }
}
