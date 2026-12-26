//
//  ConversationPromptDateTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation
import Testing
@testable import Triva

/// Vu sur l'iPhone de Ben (26/12/2026) : à « Test », Qwen3 1.7B recopiait « 2026-12-26T15:10:21Z », la ligne qui
/// précédait la question dans le prompt court.
@Suite("Date du prompt court sans recherche")
struct ConversationPromptDateTests {
    private static let date = Date(timeIntervalSince1970: 1_798_297_821) // 26/12/2026 15:10:21 UTC

    @Test("Date en toutes lettres, dans le fuseau demandé")
    func spelledOutDate() throws {
        #expect(PromptTemplates.spokenDate(Self.date, timeZone: try #require(TimeZone(identifier: "UTC"))) == "samedi 26 décembre 2026, 15:10")
        #expect(PromptTemplates.spokenDate(Self.date, timeZone: try #require(TimeZone(identifier: "Europe/Paris"))) == "samedi 26 décembre 2026, 16:10")
    }

    @Test("Aucun horodatage technique, et la date est loin de la question")
    func dateIsNotNextToTheQuestion() throws {
        let prompt = PromptTemplates.conversationPrompt(query: "Test", mode: .quick, complexity: .concise, currentDate: Self.date)
        #expect(!prompt.contains(PromptTemplates.formattedDate(Self.date)))
        let day = try #require(prompt.range(of: "26 décembre 2026"))
        let rules = try #require(prompt.range(of: "Règles :"))
        #expect(day.upperBound < rules.lowerBound)
    }
}
