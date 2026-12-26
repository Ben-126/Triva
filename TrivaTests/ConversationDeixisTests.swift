//
//  ConversationDeixisTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation
import Testing
@testable import Triva

@Suite("Demandes qui portent sur la conversation")
struct ConversationDeixisTests {
    @Test("Réécriture de la conversation : aucune recherche web, dans les trois modes", arguments: [
        "Écris-moi ça du coup",
        "Je veux que tu crées ce texte qui renvoie vers l’URL comme ça, moi je peux cliquer dessus",
        "Écris moi un texte qui écris  toute cette discussion (pas un résumé, chaque message et chaque réponse)",
        "Traduis ta réponse en anglais",
        "Traduis-le en espagnol stp",
        "Résume notre conversation",
        "Reformule ce que tu viens de dire",
        "Translate your answer into French",
        "Rewrite this please",
        "Traduce tu respuesta al inglés",
    ])
    func rewritingSkipsTheWeb(message: String) {
        let web = SearchOrchestratorTests.classification()
        for mode in ResponseMode.allCases {
            #expect(SearchRoute.resolve(for: web, hasAttachments: false, mode: mode, query: message, hasHistory: true) == .none)
        }
        #expect(SearchRoute.resolve(for: web, hasAttachments: false, query: message, hasHistory: false) == .web(.general))
    }

    @Test("Toute vraie question cherche encore, même au milieu d'une conversation", arguments: [
        "Et combien d'habitants ?",
        "Pourquoi ça marche ?",
        "C'est quoi ça ?",
        "Qui a écrit Les Misérables ?",
        "Écris un article sur la tour Eiffel",
        "Résume ce texte de loi sur le climat",
        "Qui a créé ce logo ?",
        "Résume l'actualité du jour",
        "Résume le dernier film de Nolan",
        "Vérifie ta réponse",
        "Traduis ta réponse et cherche des sources",
        "Résume cette discussion https://example.com/fil",
        "Ta réponse est fausse, quelle est la population de Lyon ?",
        "Who wrote this song?",
        "What is the population of Spain?",
        "¿Quién escribe esto?",
        "La",
        "",
    ])
    func realQuestionsStillSearch(message: String) {
        let route = SearchRoute.resolve(
            for: SearchOrchestratorTests.classification(), hasAttachments: false, query: message, hasHistory: true
        )
        #expect(route == .web(.general))
    }
}
