//
//  FormatLocaleTests.swift
//  TrivaTests
//
//  Chantier 2.6 (C7) : trois formats qui étaient figés sur `fr_FR` suivent désormais la langue de l'app
//  (`Locale.autoupdatingCurrent` par défaut) et acceptent une `locale` explicite :
//  `ByteCountText`, `CalculationResultFormatter`, `RelativeDateLabel`. Chaque test passe sa locale : le résultat
//  ne dépend jamais de la machine (les tests tournent en français, mais ceux-ci n'en ont pas besoin).
//

import Testing
import Foundation
@testable import Triva

// Suite non isolée : les trois types testés sont `nonisolated`.
struct FormatLocaleTests {
    private let french = Locale(identifier: "fr_FR")
    private let english = Locale(identifier: "en_US")
    private let spanish = Locale(identifier: "es_ES")

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Dimanche 4 octobre 2026, 13:00 UTC.
    private var now: Date {
        DateComponents(calendar: calendar, timeZone: TimeZone(identifier: "UTC"), year: 2026, month: 10, day: 4, hour: 13).date!
    }

    // MARK: - ByteCountText

    @Test("Tailles : unités et virgule du français")
    func byteCountFrench() {
        let megabytes = ByteCountText.string(forByteCount: Int64(430_000_000), locale: french)
        let gigabytes = ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: french)
        #expect(megabytes.contains("Mo") && !megabytes.contains("MB"))
        #expect(gigabytes.contains("Go") && gigabytes.contains(","))
    }

    @Test("Tailles : unités et point décimal de l'anglais")
    func byteCountEnglish() {
        let megabytes = ByteCountText.string(forByteCount: Int64(430_000_000), locale: english)
        let gigabytes = ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: english)
        #expect(megabytes.contains("MB") && !megabytes.contains("Mo"))
        #expect(gigabytes.contains("GB") && gigabytes.contains(".") && !gigabytes.contains(","))
    }

    @Test("Tailles : virgule décimale de l'espagnol")
    func byteCountSpanish() {
        let gigabytes = ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: spanish)
        #expect(gigabytes.contains("GB") && gigabytes.contains(","))
    }

    @Test("Tailles non signées : la locale est transmise")
    func byteCountUnsignedPassesTheLocale() {
        #expect(ByteCountText.string(forByteCount: UInt64(1_050_000_000), locale: english).contains("GB"))
        #expect(ByteCountText.string(forByteCount: UInt64(1_050_000_000), locale: french).contains("Go"))
        #expect(!ByteCountText.string(forByteCount: UInt64.max, locale: english).isEmpty)
    }

    // MARK: - CalculationResultFormatter

    @Test("Résultat de calcul : virgule décimale en français et en espagnol, point en anglais")
    func calculationDecimalSeparator() {
        #expect(CalculationResultFormatter.format(0.30000000000000004, locale: french) == "0,3")
        #expect(CalculationResultFormatter.format(0.30000000000000004, locale: spanish) == "0,3")
        #expect(CalculationResultFormatter.format(0.30000000000000004, locale: english) == "0.3")
    }

    @Test("Résultat de calcul : milliers groupés selon la langue")
    func calculationGrouping() throws {
        let inEnglish = try #require(CalculationResultFormatter.format(1_234_567, locale: english))
        let inSpanish = try #require(CalculationResultFormatter.format(1_234_567, locale: spanish))
        let inFrench = try #require(CalculationResultFormatter.format(1_234_567, locale: french))
        #expect(inEnglish == "1,234,567")
        #expect(inSpanish == "1.234.567")
        #expect(inFrench.filter(\.isNumber) == "1234567" && !inFrench.contains(",") && !inFrench.contains("."))
    }

    @Test("Résultat de calcul : bruit binaire, zéro et notation scientifique ne dépendent pas de la langue")
    func calculationRulesAreLanguageIndependent() {
        for locale in [french, english, spanish] {
            #expect(CalculationResultFormatter.format(36.000000000000004, locale: locale) == "36")
            #expect(CalculationResultFormatter.format(-0.0, locale: locale) == "0")
            #expect(CalculationResultFormatter.format(1e20, locale: locale) == "1e20")
            #expect(CalculationResultFormatter.format(.nan, locale: locale) == nil)
        }
    }

    // MARK: - RelativeDateLabel

    @Test("Date relative : français")
    func relativeDateFrench() {
        let twoHoursAgo = now.addingTimeInterval(-2 * 3600)
        #expect(RelativeDateLabel.text(for: twoHoursAgo, relativeTo: now, calendar: calendar, locale: french) == "Il y a 2 heures")
        #expect(RelativeDateLabel.text(for: now.addingTimeInterval(7200), relativeTo: now, calendar: calendar, locale: french) == "Maintenant")
    }

    @Test("Date relative : anglais")
    func relativeDateEnglish() {
        let twoHoursAgo = now.addingTimeInterval(-2 * 3600)
        #expect(RelativeDateLabel.text(for: twoHoursAgo, relativeTo: now, calendar: calendar, locale: english) == "2 hours ago")
        #expect(RelativeDateLabel.text(for: now.addingTimeInterval(7200), relativeTo: now, calendar: calendar, locale: english) == "Now")
    }

    @Test("Date relative : espagnol")
    func relativeDateSpanish() {
        let twoHoursAgo = now.addingTimeInterval(-2 * 3600)
        #expect(RelativeDateLabel.text(for: twoHoursAgo, relativeTo: now, calendar: calendar, locale: spanish) == "Hace 2 horas")
        #expect(RelativeDateLabel.text(for: now.addingTimeInterval(7200), relativeTo: now, calendar: calendar, locale: spanish) == "Ahora")
    }

    @Test("Date longue : une forme par langue")
    func longDate() {
        #expect(RelativeDateLabel.longDate(now, calendar: calendar, locale: french) == "4 octobre 2026")
        #expect(RelativeDateLabel.longDate(now, calendar: calendar, locale: english) == "October 4, 2026")
        #expect(RelativeDateLabel.longDate(now, calendar: calendar, locale: spanish) == "4 de octubre de 2026")
    }

    @Test("Sans locale donnée : celle de l'app (le français dans les tests)")
    func defaultLocaleIsTheAppLocale() {
        #expect(RelativeDateLabel.locale.identifier == Locale.autoupdatingCurrent.identifier)
        #expect(RelativeDateLabel.longDate(now, calendar: calendar) == RelativeDateLabel.longDate(now, calendar: calendar, locale: .autoupdatingCurrent))
        #expect(RelativeDateLabel.text(for: now.addingTimeInterval(-3600), relativeTo: now, calendar: calendar)
                == RelativeDateLabel.text(for: now.addingTimeInterval(-3600), relativeTo: now, calendar: calendar, locale: .autoupdatingCurrent))
        #expect(CalculationResultFormatter.format(0.5) == CalculationResultFormatter.format(0.5, locale: .autoupdatingCurrent))
        #expect(ByteCountText.string(forByteCount: Int64(1_050_000_000)) == ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: .autoupdatingCurrent))
    }
}
