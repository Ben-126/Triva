//
//  SpanishStopWordsTests.swift
//  TrivaTests
//
//  Mission W29-CODE (2.6, restes) : l'app existe en espagnol, mais les mots vides de la pertinence (sources web,
//  médias, repli de similarité) ne connaissaient que le français et l'anglais. Une question espagnole gardait donc
//  « busca », « cuál » ou « para » comme mots pleins, et Wikipédia espagnole n'était pas interrogée.
//

import Foundation
import Testing
@testable import Triva

@MainActor
@Suite("Espagnol : mots vides, médias, Wikipédia")
struct SpanishStopWordsTests {
    // MARK: - LexicalRelevance

    @Test("Verbes de consigne, interrogatifs et outils grammaticaux espagnols sont retirés : il reste le sujet")
    func lexicalRelevanceDropsSpanishStopWords() {
        #expect(LexicalRelevance(query: "Explica con detalle cómo funciona la fotosíntesis").terms == ["fotosintesi"])
        #expect(LexicalRelevance(query: "¿Cuál es la capital de Japón?").terms == ["capital", "japon"])
        #expect(LexicalRelevance(query: "Dime el precio de una entrada para la Torre Eiffel").terms == ["precio", "entrada", "torre", "eiffel"])
        #expect(LexicalRelevance(query: "¿Cuál es el método, la manera o el principio?").terms.isEmpty)
    }

    @Test("Les mots pleins espagnols qui ressemblent à du français ou de l'anglais restent des mots pleins")
    func lexicalRelevanceKeepsSpanishContentWords() {
        let terms = LexicalRelevance(query: "Receta de paella con mariscos").terms
        #expect(terms == ["receta", "paella", "marisco"])
    }

    @Test("Wikipédia reçoit les mots pleins d'une question espagnole")
    func wikipediaSearchTermsForSpanishQuestion() {
        #expect(WikipediaSearchProvider.searchTerms(for: "Explícame cómo funciona la fotosíntesis") == "fotosíntesis")
        #expect(WikipediaSearchProvider.searchTerms(for: "¿Cuál es la historia de la Torre Eiffel?") == "historia Torre Eiffel")
    }

    @Test("Une source espagnole pertinente passe, une source hors sujet est écartée")
    func lexicalRelevanceAssessesSpanishSources() {
        let relevance = LexicalRelevance(query: "Explícame cómo funciona la fotosíntesis")
        let off = SearXNGSearchResult(
            title: "Respiración celular", url: "https://es.wikipedia.org/wiki/Respiraci%C3%B3n_celular",
            content: "La respiración celular es un proceso que se realiza en varias etapas en la célula.",
            imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil)
        let on = SearXNGSearchResult(
            title: "Fotosíntesis", url: "https://es.wikipedia.org/wiki/Fotos%C3%ADntesis",
            content: "La fotosíntesis es la conversión de materia inorgánica en materia orgánica gracias a la luz.",
            imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil)

        #expect(relevance.assess([off]) == .offTopic(bestMatchCount: 0))
        #expect(relevance.assess([off, on]) == .relevant)
    }

    // MARK: - LexicalSimilarityScorer (repli : l'espagnol n'a pas de modèle de phrase)

    @Test("Le repli lexical ignore les mots outils espagnols", arguments: ["el", "los", "las", "una", "del", "para", "pero", "como", "cuando", "desde", "sobre", "porque"])
    func similarityScorerStopWords(word: String) {
        #expect(LexicalSimilarityScorer.tokenize(word).isEmpty)
        #expect(LexicalSimilarityScorer.tokenize("la \(word) de") .isEmpty)
    }

    @Test("Le repli lexical garde les mots porteurs espagnols")
    func similarityScorerKeepsContentWords() {
        #expect(LexicalSimilarityScorer.tokenize("La fotosíntesis de las plantas") == ["fotosintesis", "plantas"])
    }

    @Test("Deux phrases espagnoles sans mot commun hors mots outils : similarité nulle")
    func similarityIgnoresSharedSpanishFunctionWords() async {
        let scores = await LexicalSimilarityScorer().similarities(
            of: "el gato de la casa", against: ["los perros de las montañas"])
        #expect(scores == [0])
    }

    // MARK: - MediaRelevance

    @Test("« fotos de la Torre Eiffel » : « fotos » est le format, pas le sujet")
    func mediaFormatWordsInSpanish() {
        let list = [
            SearXNGSearchResult(title: "Fotos de vacaciones en la playa", url: "https://source.example/a", content: nil,
                                imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil),
            SearXNGSearchResult(title: "Galería de imágenes de boda", url: "https://source.example/b", content: nil,
                                imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil),
            SearXNGSearchResult(title: "Torre Eiffel de noche", url: "https://source.example/c", content: nil,
                                imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil),
        ]
        for query in ["fotos de la Torre Eiffel", "muéstrame imágenes de la Torre Eiffel", "busca un vídeo de la Torre Eiffel"] {
            #expect(MediaRelevance.ranked(list, for: query).map(\.title) == ["Torre Eiffel de noche"], Comment(rawValue: query))
        }
    }

    // MARK: - Wikipédia : hôte espagnol

    @Test("« es » ouvre es.wikipedia.org, « es-MX » aussi ; les autres valeurs restent sur la liste blanche",
          arguments: [("es", "es.wikipedia.org"), ("ES_mx", "es.wikipedia.org"), ("es-419", "es.wikipedia.org"),
                      ("pt", "en.wikipedia.org"), ("esp", "en.wikipedia.org"), ("../es", "en.wikipedia.org")])
    func spanishWikipediaHost(language: String, expected: String) {
        #expect(WikipediaSearchProvider.host(for: language) == expected)
    }

    @Test("La requête d'une question espagnole part vers es.wikipedia.org")
    func spanishRequestTargetsSpanishWikipedia() throws {
        let provider = WikipediaSearchProvider()
        let request = try provider.buildRequest(
            query: "Torre Eiffel historia", options: WebSearchOptions(language: "es", maxResults: 5))

        #expect(request.url?.host == "es.wikipedia.org")
    }
}
