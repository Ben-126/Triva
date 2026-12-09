//
//  AttachmentQuestionTests.swift
//  TrivaTests
//
//  Created by ben podrojsky on 09/12/2026.
//

import Testing
import Foundation
@testable import Triva

// MARK: - Question qui désigne la pièce jointe (bug iPhone du 09/12)

/// Bug : photo d'un döner kebab jointe, question « Qu est ce que c est ? ». Le classifieur, qui ne sait
/// pas qu'il y a une pièce jointe, classait en recherche web générale : Triva cherchait la PHRASE sur le
/// web (WordReference) et la réponse ignorait la photo, pourtant citée en [1].

private let webClassification = QueryClassification(
    skipSearch: false,
    personalSearch: false,
    academicSearch: false,
    discussionSearch: false,
    showWeatherWidget: false,
    showStockWidget: false,
    showCalculationWidget: false,
    standaloneFollowUp: "Qu'est-ce que c'est ?"
)

@Suite("Question déictique + pièce jointe : route")
struct AttachmentQuestionRouteTests {
    @Test(
        "Question qui désigne la pièce jointe, avec pièce jointe : route « fichiers joints » dans tous les modes",
        arguments: [ResponseMode.quick, .deep, .reliable]
    )
    func deicticQuestionWithAttachmentsUsesAttachments(mode: ResponseMode) {
        let route = SearchRoute.resolve(for: webClassification, hasAttachments: true, mode: mode, query: "Qu est ce que c est ?")
        #expect(route == .attachments)
    }

    @Test("Sans pièce jointe, la même question garde la recherche web")
    func deicticQuestionWithoutAttachmentsSearchesTheWeb() {
        let route = SearchRoute.resolve(for: webClassification, hasAttachments: false, query: "Qu'est-ce que c'est ?")
        #expect(route == .web(.general))
    }

    @Test(
        "Une question avec un vrai sujet garde la recherche web, même avec pièce jointe",
        arguments: ["Compare ce PDF avec les chiffres 2025", "Qu'est-ce que la photosynthèse ?", "What is the capital of France?"]
    )
    func questionWithSubjectKeepsTheWeb(query: String) {
        let route = SearchRoute.resolve(for: webClassification, hasAttachments: true, query: query)
        #expect(route == .web(.general))
    }
}

// MARK: - Pipeline complet (doubles)

/// Provider IA factice : classification fixe (`<user_query>`), « réponse » pour le reste.
private final class RecordingAIProvider: AIGenerating {
    private(set) var receivedPrompts: [String] = []
    let classifyResponse: String

    init(classifyResponse: String) {
        self.classifyResponse = classifyResponse
    }

    func generate(prompt: String) async throws -> String {
        receivedPrompts.append(prompt)
        return prompt.contains("<user_query>") ? classifyResponse : "réponse"
    }
}

/// Client SearXNG qui compte ses appels et rend une source « dictionnaire » sur la phrase.
private actor CountingSearXNGClient: SearXNGSearching {
    private(set) var callCount = 0

    func search(query: String, options: SearXNGSearchOptions, instance: URL) async throws -> SearXNGSearchResponse {
        callCount += 1
        let result = SearXNGSearchResult(
            title: "qu'est-ce que c'est - WordReference",
            url: "https://dictionnaire.example/quest-ce-que-cest",
            content: "« Qu'est-ce que c'est » signifie « What is it ».",
            imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil
        )
        return SearXNGSearchResponse(results: [result], suggestions: [])
    }
}

private struct ConstantScorer: TextSimilarityScoring {
    func similarities(of reference: String, against candidates: [String]) async -> [Double] {
        Array(repeating: 0.5, count: candidates.count)
    }
}

private struct NoLanguageIdentifier: TextLanguageIdentifying {
    func dominantLanguage(of text: String) -> String? { nil }
}

private let webClassificationJSON =
    #"{"classification":{"skipSearch":false,"personalSearch":false,"academicSearch":false,"discussionSearch":false,"#
    + #""showWeatherWidget":false,"showStockWidget":false,"showCalculationWidget":false},"standaloneFollowUp":"Signification de qu'est-ce que c'est"}"#

private let kebabDescription = "Description de l'image :\nUne broche verticale de viande grillée, typique d'un döner kebab."

private func photoAttachment() -> IndexedAttachment {
    IndexedAttachment(
        fileName: "Photo.jpg",
        kind: .image,
        pageCount: nil,
        characterCount: kebabDescription.count,
        isTruncated: false,
        isCopyRestricted: false,
        chunks: [AttachmentChunk(index: 0, text: kebabDescription, pageRange: nil)]
    )
}

@MainActor
private func makeOrchestrator(client: CountingSearXNGClient, aiProvider: RecordingAIProvider, mode: ResponseMode) -> SearchOrchestrator {
    SearchOrchestrator(
        failoverManager: FailoverManager(client: client, instances: [uploadsTestInstance]),
        aiProvider: aiProvider,
        responseMode: mode,
        scrapeService: UploadsUnusedScrapeService(),
        sourceRanker: SourceRanker(
            relevanceScorer: ConstantScorer(),
            duplicateScorer: ConstantScorer(),
            languageIdentifier: NoLanguageIdentifier()
        ),
        widgets: []
    )
}

@MainActor
@Suite("Question déictique + photo : pipeline")
struct AttachmentQuestionPipelineTests {
    @Test(
        "« Qu est ce que c est ? » + photo : aucune recherche web, la description est dans le prompt final, sans reformulation",
        arguments: [ResponseMode.quick, .reliable]
    )
    func photoQuestionAnswersFromTheDescription(mode: ResponseMode) async throws {
        let client = CountingSearXNGClient()
        let aiProvider = RecordingAIProvider(classifyResponse: webClassificationJSON)
        let orchestrator = makeOrchestrator(client: client, aiProvider: aiProvider, mode: mode)

        let result = try await orchestrator.answer(
            query: "Qu est ce que c est ?",
            attachments: AttachmentSearchIndex(attachments: [photoAttachment()], scorer: UploadsTableScorer([:]))
        )

        #expect(await client.callCount == 0)
        #expect(result.artifacts.attachmentSourceCount == 1)
        #expect(result.sources.count == 1)
        let finalPrompt = try #require(aiProvider.receivedPrompts.last)
        #expect(finalPrompt.contains("döner kebab"))
        #expect(!finalPrompt.contains("WordReference"))
        #expect(!finalPrompt.contains("Signification de qu'est-ce que c'est"))
        #expect(finalPrompt.contains(SearchOrchestrator.attachmentQuestionInstruction))
    }

    @Test("Question avec un vrai sujet + photo : la recherche web a lieu, sans la consigne « pièce jointe »")
    func questionWithSubjectStillSearchesTheWeb() async throws {
        let client = CountingSearXNGClient()
        let aiProvider = RecordingAIProvider(classifyResponse: webClassificationJSON)
        let orchestrator = makeOrchestrator(client: client, aiProvider: aiProvider, mode: .quick)

        _ = try await orchestrator.answer(
            query: "Compare cette photo avec les prix du kebab en 2025",
            attachments: AttachmentSearchIndex(attachments: [photoAttachment()], scorer: UploadsTableScorer([:]))
        )

        #expect(await client.callCount > 0)
        let finalPrompt = try #require(aiProvider.receivedPrompts.last)
        #expect(finalPrompt.contains("döner kebab"))
        #expect(!finalPrompt.contains(SearchOrchestrator.attachmentQuestionInstruction))
    }
}

// MARK: - Détecteur (logique pure)

@Suite("AttachmentDeixis : question qui désigne la pièce jointe")
struct AttachmentDeixisTests {
    @Test(
        "Questions déictiques reconnues (FR / EN / ES / CA, apostrophes et espaces d'iPhone)",
        arguments: [
            "Qu est ce que c est ?",                 // texte exact de Ben, sans apostrophes
            "Qu'est-ce que c'est ?",
            "Qu\u{2019}est-ce que c\u{2019}est\u{00A0}?", // apostrophe typographique + espace insécable
            "Qu\u{02BC}est-ce que c\u{02BC}est\u{202F}?", // U+02BC + espace fine insécable
            "C'est quoi ça ?",
            "C'est quoi ce truc ?",
            "Qu'y a-t-il sur la photo ?",
            "Décris cette image",
            "Qui est-ce ?",
            "What is this?",
            "What's that?",
            "What am I looking at?",
            "Describe this picture, please",
            "¿Qué es esto?",
            "¿Qué hay en la foto?",
            "Què és això?",
            "Descriu aquesta imatge",
        ]
    )
    func recognizesDeicticQuestions(query: String) {
        #expect(AttachmentDeixis.refersToAttachment(query))
    }

    @Test(
        "Questions avec un sujet, ou sans déclencheur : non reconnues",
        arguments: [
            "Compare ce PDF avec les chiffres 2025",
            "Qu'est-ce que la photosynthèse ?",
            "C'est quoi le PIB de la France ?",
            "What is the capital of France?",
            "What is love?",
            "¿Qué es la fotosíntesis?",
            "Què és la fotosíntesi?",
            "Merci",
            "Bonjour",
            "",
            "   ",
            "Qu'est-ce que c'est que ce plat servi à Berlin dans les années 1970 avec du pain et de la sauce ?",
        ]
    )
    func rejectsQuestionsWithASubject(query: String) {
        #expect(!AttachmentDeixis.refersToAttachment(query))
    }

    @Test("Normalisation : minuscules, sans accents, apostrophes et traits d'union séparés, « ¿ » retiré")
    func normalizesWords() {
        #expect(AttachmentDeixis.normalizedWords("¿Qué ES\u{00A0}esto?") == ["que", "es", "esto"])
        #expect(AttachmentDeixis.normalizedWords("Qu\u{2019}est-ce") == ["qu", "est", "ce"])
    }
}

// MARK: - Consigne dans le prompt (gabarits complet et concis)

@Suite("Consigne « question sur les fichiers joints » dans le prompt")
struct AttachmentQuestionPromptTests {
    private static let attachmentSource = SearXNGSearchResult(
        title: "Photo.jpg",
        url: "triva-attachment:00000000-0000-0000-0000-000000000000",
        content: kebabDescription,
        imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil
    )

    @Test(
        "Avec le drapeau : consigne juste avant la question, qui reste la dernière ligne",
        arguments: [WriterPromptComplexity.full, .concise]
    )
    func instructionPrecedesTheQuestion(complexity: WriterPromptComplexity) throws {
        let query = "Qu est ce que c est ?"
        let prompt = SearchOrchestrator.buildPrompt(
            query: query, sources: [Self.attachmentSource], mode: .quick, complexity: complexity,
            widgetContext: "Météo : 12 °C", questionTargetsAttachments: true
        )
        let instruction = try #require(prompt.range(of: SearchOrchestrator.attachmentQuestionInstruction))
        let widgets = try #require(prompt.range(of: "<donnees_widgets>"))
        let question = try #require(prompt.range(of: query, options: .backwards))
        #expect(widgets.lowerBound < instruction.lowerBound)
        #expect(instruction.upperBound <= question.lowerBound)
        #expect(prompt.hasSuffix(query))
        #expect(prompt.contains("döner kebab"))
    }

    @Test("Sans le drapeau : prompt inchangé", arguments: [WriterPromptComplexity.full, .concise])
    func noInstructionWithoutTheFlag(complexity: WriterPromptComplexity) {
        let prompt = SearchOrchestrator.buildPrompt(query: "Qu est ce que c est ?", sources: [Self.attachmentSource], mode: .quick, complexity: complexity)
        #expect(!prompt.contains(SearchOrchestrator.attachmentQuestionInstruction))
    }
}
