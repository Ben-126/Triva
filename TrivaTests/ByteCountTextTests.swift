//
//  ByteCountTextTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 12/11/2026.
//

import Testing
import Foundation
@testable import Triva

@Suite("ByteCountText — tailles en français")
struct ByteCountTextTests {
    /// Langue explicite (§3.2 du chantier 2.6) : ces tests ne dépendent plus de la langue du Mac.
    private let french = Locale(identifier: "fr_FR")

    @Test("Les unités sont françaises (Mo, Go), jamais MB ni GB")
    func unitsAreFrench() {
        let megabytes = ByteCountText.string(forByteCount: Int64(430_000_000), locale: french)
        let gigabytes = ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: french)
        #expect(megabytes.contains("Mo"))
        #expect(gigabytes.contains("Go"))
        #expect(!megabytes.contains("MB"))
        #expect(!gigabytes.contains("GB"))
    }

    @Test("Virgule décimale française")
    func decimalSeparatorIsComma() {
        #expect(ByteCountText.string(forByteCount: Int64(1_050_000_000), locale: french).contains(","))
    }

    @Test("Une taille non signée géante ne plante pas")
    func hugeUnsignedValueIsClamped() {
        #expect(!ByteCountText.string(forByteCount: UInt64.max, locale: french).isEmpty)
    }
}
