//
//  SpokenAnswerTextLocaleTests.swift
//  TrivaTests
//
//  Chantier 2.6 (C7) : les mots que la voix dit à la place d'un bloc de code et d'une adresse suivent la langue
//  de la RÉPONSE (celle que détecte le centre de lecture), pas celle de l'interface : la voix choisie parle la
//  langue de la réponse, et un « bloc de code » dit avec un accent anglais dans une réponse française serait faux.
//
//  Aucun catalogue de traduction n'existe encore au moment de cette mission : les tests vérifient donc
//  - le français (langue source), explicite et par défaut ;
//  - les invariants qui resteront vrais après T2 (langue inconnue : repli sur le français, jamais de texte vide) ;
//  - le trajet de la langue (résolveur -> énoncés) ;
//  - les remplacements en anglais et en espagnol, qui ne tournent que lorsque le catalogue les contient
//    (`.enabled(if:)`) : ils se réveillent d'eux-mêmes quand T2 aura écrit les traductions.
//

import Testing
import Foundation
@testable import Triva

// Suite non isolée : `SpokenAnswerText` est `nonisolated`.
struct SpokenAnswerTextLocaleTests {

    /// Vrai quand le catalogue compilé a une traduction anglaise du mot « lien ».
    private static let catalogHasTranslations =
        SpokenAnswerText.placeholder(.link, forLanguage: "en") != SpokenAnswerText.placeholder(.link, forLanguage: "fr")

    @Test("Français explicite : « (bloc de code) » et « lien »", arguments: ["fr", "fr-FR", "fr_FR"])
    func frenchPlaceholders(language: String) {
        #expect(SpokenAnswerText.placeholder(.codeBlock, forLanguage: language) == "(bloc de code)")
        #expect(SpokenAnswerText.placeholder(.link, forLanguage: language) == "lien")
    }

    @Test("Sans langue donnée : celle de l'app (le français dans les tests)")
    func defaultLanguageIsTheAppLanguage() {
        #expect(SpokenAnswerText.placeholder(.codeBlock, forLanguage: nil) == "(bloc de code)")
        #expect(SpokenAnswerText.placeholder(.link, forLanguage: nil) == "lien")
        #expect(SpokenAnswerText.placeholder(.link, forLanguage: "") == "lien")
    }

    @Test("Langue sans traduction : repli sur l'anglais (comme le système), jamais un texte vide", arguments: ["xx", "ja-JP", "pt-BR"])
    func unknownLanguageFallsBackToEnglish(language: String) {
        #expect(SpokenAnswerText.placeholder(.codeBlock, forLanguage: language) == "(code block)")
        #expect(SpokenAnswerText.placeholder(.link, forLanguage: language) == "link")
    }

    @Test("Les codes de langue de la détection sont tous acceptés", arguments: ["en", "en-US", "en_GB", "es", "es-ES", "es_MX"])
    func detectionCodesAreAccepted(language: String) {
        #expect(!SpokenAnswerText.placeholder(.codeBlock, forLanguage: language).isEmpty)
        #expect(!SpokenAnswerText.placeholder(.link, forLanguage: language).isEmpty)
    }

    @Test("Les énoncés reçoivent les mots de la langue demandée")
    func utterancesUseTheRequestedLanguage() {
        let body = "Voir https://example.com/a ici.\n\n```\nlet x = 1\n```"
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body, language: "fr-FR") == ["Voir lien ici.", "(bloc de code)"])
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body, language: nil) == ["Voir lien ici.", "(bloc de code)"])
        #expect(SpokenAnswerText.utterances(tldr: nil, body: body) == ["Voir lien ici.", "(bloc de code)"])
    }

    @Test("L'échantillon qui sert à détecter la langue ne contient aucun mot de remplacement")
    func languageSampleHasNoPlaceholders() {
        let body = "Read https://example.com/a here, it is the full guide.\n\n```\nlet x = 1\n```\n\nThat is all."
        let sample = SpokenAnswerText.languageSample(tldr: "In short, yes.", body: body)
        #expect(!sample.contains("(bloc de code)"))
        #expect(!sample.contains("lien"))
        #expect(!sample.contains("http"))
        #expect(!sample.contains("let x"))
        #expect(sample.contains("In short, yes."))
        #expect(sample.contains("That is all."))
    }

    @Test("Réponse faite seulement d'un bloc de code : échantillon vide")
    func languageSampleOfCodeOnlyIsEmpty() {
        #expect(SpokenAnswerText.languageSample(tldr: nil, body: "```\ncode\n```").isEmpty)
        #expect(SpokenAnswerText.languageSample(tldr: nil, body: "").isEmpty)
    }

    // MARK: - Anglais et espagnol (réveillés par T2)

    @Test("Anglais : mots traduits, différents du français",
          .enabled(if: catalogHasTranslations, "Le catalogue n'a pas encore les traductions (mission T2)."))
    func englishPlaceholders() {
        let code = SpokenAnswerText.placeholder(.codeBlock, forLanguage: "en-US")
        let link = SpokenAnswerText.placeholder(.link, forLanguage: "en")
        #expect(!code.isEmpty && code != "(bloc de code)")
        #expect(!link.isEmpty && link != "lien")
    }

    @Test("Espagnol : mots traduits, différents du français et de l'anglais",
          .enabled(if: catalogHasTranslations, "Le catalogue n'a pas encore les traductions (mission T2)."))
    func spanishPlaceholders() {
        let code = SpokenAnswerText.placeholder(.codeBlock, forLanguage: "es-ES")
        let link = SpokenAnswerText.placeholder(.link, forLanguage: "es")
        #expect(!code.isEmpty && code != "(bloc de code)" && code != SpokenAnswerText.placeholder(.codeBlock, forLanguage: "en"))
        #expect(!link.isEmpty && link != "lien" && link != SpokenAnswerText.placeholder(.link, forLanguage: "en"))
    }
}

/// Le centre de lecture détecte la langue sur le texte de la réponse SANS les mots de remplacement, puis les
/// demande dans cette langue.
@MainActor
@Suite("Centre de lecture : langue des remplacements")
struct SpeechPlaybackCenterLanguageTests {

    private func makeCenter(language: String, seen: @escaping (String) -> Void = { _ in }) -> (SpeechPlaybackCenter, FakeSpeechSynthesizer) {
        let synthesizer = FakeSpeechSynthesizer()
        let center = SpeechPlaybackCenter(synthesizer: synthesizer, languageResolver: { text in
            seen(text)
            return language
        })
        return (center, synthesizer)
    }

    @Test("Le résolveur voit la réponse sans « (bloc de code) » ni « lien »")
    func resolverSeesTheAnswerWithoutPlaceholders() {
        var seenText: String?
        let (center, _) = makeCenter(language: "en") { seenText = $0 }
        center.play(answerID: UUID(), tldr: "Short answer.", body: "See https://example.com/a for details.\n\n```\ncode\n```\n\nDone.")
        let text = seenText ?? ""
        #expect(text.contains("Short answer."))
        #expect(text.contains("Done."))
        #expect(!text.contains("(bloc de code)"))
        #expect(!text.contains("lien"))
        #expect(!text.contains("http"))
    }

    @Test("Le code de langue du résolveur part tel quel au synthétiseur")
    func languageCodeReachesTheSynthesizer() {
        let (center, synthesizer) = makeCenter(language: "es-ES")
        center.play(answerID: UUID(), tldr: nil, body: "Hola.\n\n```\ncode\n```")
        #expect(synthesizer.requests.count == 1)
        #expect(synthesizer.requests[0].languageCode == "es-ES")
        #expect(synthesizer.requests[0].utterances.count == 2)
        #expect(synthesizer.requests[0].utterances[0] == "Hola.")
    }

    @Test("Réponse en français : les mots de remplacement français")
    func frenchAnswerKeepsFrenchWords() {
        let (center, synthesizer) = makeCenter(language: "fr-FR")
        center.play(answerID: UUID(), tldr: nil, body: "Voir https://example.com/a ici.\n\n```\ncode\n```")
        #expect(synthesizer.requests[0].utterances == ["Voir lien ici.", "(bloc de code)"])
    }

    @Test("Réponse faite seulement de code : la lecture a lieu, dans la langue donnée par le résolveur")
    func codeOnlyAnswerStillPlays() {
        var calls = 0
        let (center, synthesizer) = makeCenter(language: "fr-FR") { _ in calls += 1 }
        #expect(center.play(answerID: UUID(), tldr: nil, body: "```\ncode\n```"))
        #expect(calls == 1)
        #expect(synthesizer.requests[0].utterances == ["(bloc de code)"])
    }
}
