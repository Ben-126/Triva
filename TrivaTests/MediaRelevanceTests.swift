//
//  MediaRelevanceTests.swift
//  TrivaTests
//
//  Mission EF (essai réel de Ben, 01/12) : « dans la recherche des photos ou vidéos d'un sujet précis, vers la fin, des
//  résultats sans aucun rapport ». Les moteurs d'images et de vidéos rendent leur liste dans leur ordre, queue
//  incluse ; le filtre garde ce qui parle de la requête, classé par mots repris. Cas simulés d'après des listes réelles
//  de ce genre (titres de pages d'images, de vidéos).
//

import Foundation
import Testing
@testable import Triva

@MainActor
@Suite("MediaRelevance")
struct MediaRelevanceTests {
    private func result(
        _ title: String,
        url: String = "https://source.example/page",
        imgSrc: String? = nil,
        content: String? = nil
    ) -> SearXNGSearchResult {
        SearXNGSearchResult(title: title, url: url, content: content, imgSrc: imgSrc, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil)
    }

    private func titles(_ results: [SearXNGSearchResult]) -> [String] { results.map(\.title) }

    /// Une liste d'images du genre de celle que Ben a vue : bons résultats d'abord, puis des sujets voisins, puis du bruit.
    private var eiffelList: [SearXNGSearchResult] {
        [
            result("Tour Eiffel la nuit - Paris illuminée"),
            result("La tour Eiffel de nuit, scintillement"),
            result("Eiffel Tower at night", url: "https://source.example/eiffel-tower-at-night"),
            result("Tour Eiffel nuit : les meilleurs points de vue"),
            result("Tour Eiffel en construction, 1888"),
            result("Arc de Triomphe de nuit"),
            result("Montagne enneigée au lever du soleil"),
            result("Recette de la tarte aux pommes"),
            result("Tour de France 2025 : le classement"),
            result("Chaton endormi sur un canapé"),
        ]
    }

    @Test("Un sujet précis : les résultats sans rapport de la fin de liste disparaissent")
    func dropsUnrelatedTail() {
        let ranked = MediaRelevance.ranked(eiffelList, for: "photos tour Eiffel nuit")
        let names = titles(ranked)
        #expect(names.prefix(2) == ["Tour Eiffel la nuit - Paris illuminée", "La tour Eiffel de nuit, scintillement"])
        #expect(!names.contains("Recette de la tarte aux pommes"))
        #expect(!names.contains("Montagne enneigée au lever du soleil"))
        #expect(!names.contains("Chaton endormi sur un canapé"))
        #expect(!names.contains("Tour de France 2025 : le classement"))
    }

    @Test("Le mot « photos » de la requête n'est pas un sujet : il ne fait pas passer un résultat")
    func mediaWordsAreNotTopics() {
        let list = [result("Photos de vacances à la plage"), result("Galerie photo de mariage"), result("Tour Eiffel la nuit")]
        let ranked = MediaRelevance.ranked(list, for: "photos tour Eiffel")
        #expect(titles(ranked) == ["Tour Eiffel la nuit"])
    }

    @Test("Classés par nombre de mots repris, à égalité dans l'ordre d'origine")
    func rankedByMatchCount() {
        let list = [
            result("Eiffel, ingénieur"),
            result("Tour Eiffel nuit"),
            result("Tour Eiffel de nuit, vue du Trocadéro"),
            result("Eiffel Tower, tour métallique"),
            result("Tour Eiffel illuminée la nuit"),
        ]
        let ranked = MediaRelevance.ranked(list, for: "tour Eiffel nuit")
        // 3 mots repris : les trois premiers dans leur ordre d'origine ; 2 mots ensuite.
        #expect(titles(ranked).prefix(3) == ["Tour Eiffel nuit", "Tour Eiffel de nuit, vue du Trocadéro", "Tour Eiffel illuminée la nuit"])
        #expect(!titles(ranked).contains("Eiffel, ingénieur"))
    }

    @Test("Accents, majuscules et pluriels ne comptent pas")
    func accentsAndPlurals() {
        let list = [result("TOURS EIFFEL ILLUMINÉES"), result("Bateaux sur la Seine")]
        let ranked = MediaRelevance.ranked(list, for: "tour eiffel illuminée")
        #expect(titles(ranked) == ["TOURS EIFFEL ILLUMINÉES"])
    }

    @Test("Le nom du fichier de l'image compte : un titre pauvre mais une image bien nommée reste")
    func imageFileNameCounts() {
        let list = [
            result("Image 1", imgSrc: "https://cdn.example/photos/tour-eiffel-nuit-2024.jpg"),
            result("Image 2", imgSrc: "https://cdn.example/photos/IMG_4821.jpg"),
        ]
        let ranked = MediaRelevance.ranked(list, for: "tour Eiffel nuit")
        #expect(titles(ranked) == ["Image 1"])
    }

    @Test("Peu de bons résultats : les voisins (un mot repris) complètent, jamais ceux sans aucun mot")
    func fewStrongKeepsNeighbours() {
        let list = [
            result("Tour Eiffel nuit"),
            result("Tour Eiffel au lever du jour"),
            result("Quartier de la défense, nuit"),
            result("Recette de la tarte aux pommes"),
        ]
        let ranked = MediaRelevance.ranked(list, for: "tour Eiffel nuit")
        #expect(titles(ranked) == ["Tour Eiffel nuit", "Tour Eiffel au lever du jour", "Quartier de la défense, nuit"])
    }

    @Test("Assez de bons résultats : les voisins à un seul mot sont écartés")
    func enoughStrongDropsNeighbours() {
        var list = (1...4).map { result("Tour Eiffel nuit \($0)") }
        list.append(result("Quartier de la défense, nuit"))
        let ranked = MediaRelevance.ranked(list, for: "tour Eiffel nuit")
        #expect(ranked.count == 4)
    }

    @Test("Un seul mot plein (« Japon ») : il faut le reprendre")
    func singleTerm() {
        let list = [result("Temple au Japon"), result("Montagne en Suisse"), result("Japonais en kimono")]
        let ranked = MediaRelevance.ranked(list, for: "photos Japon")
        #expect(titles(ranked) == ["Temple au Japon", "Japonais en kimono"])
    }

    @Test("Aucun résultat ne reprend un seul mot (titres dans une autre langue) : la liste reste telle quelle")
    func nothingMatchesKeepsEverything() {
        let list = [result("東京タワーの夜景"), result("Tokyo Tower"), result("夜の東京")]
        let ranked = MediaRelevance.ranked(list, for: "photos tour de Tokyo la nuit")
        // « tokyo » est repris par un résultat : filtré. Une liste sans AUCUN mot repris reste entière.
        #expect(titles(ranked) == ["Tokyo Tower"])
        let none = MediaRelevance.ranked(list, for: "photos Kyoto")
        #expect(titles(none) == titles(list))
    }

    @Test("Une requête sans mot plein (seulement des mots vides ou « photos ») : rien à juger, liste inchangée")
    func nothingToJudge() {
        let list = [result("Un chat"), result("Un chien")]
        #expect(titles(MediaRelevance.ranked(list, for: "montre-moi des photos")) == titles(list))
        #expect(titles(MediaRelevance.ranked(list, for: "")) == titles(list))
    }

    @Test("Liste vide : liste vide")
    func emptyList() {
        #expect(MediaRelevance.ranked([], for: "photos Japon").isEmpty)
    }

    // MARK: - Branchement dans les services

    @Test("Images : le tri se fait AVANT la borne de 10, donc un bon résultat tardif passe devant du bruit en tête")
    func imagesFilterBeforeLimit() {
        var list = (1...6).map { result("Bruit \($0)", url: "https://source.example/noise\($0)", imgSrc: "https://img.example/noise\($0).jpg") }
        list += (1...12).map { result("Tour Eiffel nuit \($0)", url: "https://source.example/e\($0)", imgSrc: "https://img.example/e\($0).jpg") }
        let mapped = ImageSearchService.filterAndMap(list, maxResults: 10, relevantTo: "photos tour Eiffel nuit")
        #expect(mapped.count == 10)
        #expect(mapped.allSatisfy { $0.title.hasPrefix("Tour Eiffel nuit") })
    }

    @Test("Images : sans requête (appelants d'avant), rien ne change")
    func imagesWithoutQueryUnchanged() {
        let list = [result("Bruit", imgSrc: "https://img.example/a.jpg"), result("Tour Eiffel", imgSrc: "https://img.example/b.jpg")]
        let mapped = ImageSearchService.filterAndMap(list, maxResults: 10)
        #expect(mapped.map(\.title) == ["Bruit", "Tour Eiffel"])
    }

    @Test("Vidéos : le titre ET l'extrait comptent, le bruit de fin de liste disparaît")
    func videosFilterTail() {
        func video(_ title: String, content: String? = nil, id: Int) -> SearXNGSearchResult {
            SearXNGSearchResult(
                title: title, url: "https://youtube.example/watch?v=\(id)", content: content, imgSrc: nil, thumbnailSrc: nil,
                thumbnail: "https://img.example/t\(id).jpg", author: nil, iframeSrc: nil
            )
        }
        let list = [
            video("Documentaire : la construction de la tour Eiffel", id: 1),
            video("Visite de nuit", content: "Escalade de la tour Eiffel illuminée", id: 2),
            video("Eiffel Tower night timelapse", id: 3),
            video("Tour Eiffel la nuit, drone 4K", id: 4),
            video("Top 10 des recettes faciles", id: 5),
            video("Match de football : résumé", id: 6),
        ]
        let mapped = VideoSearchService.filterAndMap(list, maxResults: 10, relevantTo: "vidéos tour Eiffel nuit")
        let names = mapped.map(\.title)
        #expect(!names.contains("Top 10 des recettes faciles"))
        #expect(!names.contains("Match de football : résumé"))
        #expect(names.contains("Visite de nuit"))
    }
}
