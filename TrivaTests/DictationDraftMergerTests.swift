//
//  DictationDraftMergerTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §2 : fusion du texte dicté avec le texte déjà tapé.
//

import Testing
import Foundation
@testable import Triva

@Suite("Dictée : fusion du brouillon")
struct DictationDraftMergerTests {

    private func merged(base: String = "", maxLength: Int? = nil, _ chunks: [DictationChunk]) -> DictationDraftMerger {
        chunks.reduce(DictationDraftMerger(base: base, maxLength: maxLength)) { $0.applying($1) }
    }

    private func volatile(_ text: String) -> DictationChunk { DictationChunk(text: text, isFinal: false) }
    private func final(_ text: String) -> DictationChunk { DictationChunk(text: text, isFinal: true) }

    @Test("Sans rien reçu, le brouillon est le texte tapé tel quel")
    func nothingReceived() {
        #expect(DictationDraftMerger(base: "Salut").text == "Salut")
        #expect(DictationDraftMerger(base: "").text == "")
        #expect(DictationDraftMerger(base: "Salut ").text == "Salut ")
    }

    @Test("Un morceau provisoire s'affiche tout de suite")
    func volatileShows() {
        #expect(merged([volatile("bon")]).text == "bon")
    }

    @Test("Le morceau provisoire est remplacé à chaque résultat, pas cumulé")
    func volatileIsReplaced() {
        #expect(merged([volatile("bon"), volatile("bonjour"), volatile("bonjour tout")]).text == "bonjour tout")
    }

    @Test("Les morceaux finaux s'accumulent, séparés par un seul espace")
    func finalsAccumulate() {
        #expect(merged([final("Bonjour"), final("tout le monde")]).text == "Bonjour tout le monde")
    }

    @Test("Un final remplace le provisoire qu'il termine")
    func finalReplacesVolatile() {
        let result = merged([volatile("bon"), volatile("bonjour"), final("Bonjour,")])
        #expect(result.text == "Bonjour,")
        #expect(result.volatile.isEmpty)
    }

    @Test("Un final puis un nouveau provisoire : le final reste, le provisoire suit")
    func finalThenVolatile() {
        #expect(merged([final("Bonjour"), volatile("tout")]).text == "Bonjour tout")
        #expect(merged([final("Bonjour"), volatile("tout"), volatile("tout le")]).text == "Bonjour tout le")
        #expect(merged([final("Bonjour"), volatile("tout"), final("tout le monde")]).text == "Bonjour tout le monde")
    }

    @Test("Le texte déjà tapé est gardé et la dictée s'ajoute après un espace")
    func typedTextIsKept() {
        #expect(merged(base: "Quelle est", [volatile("la capitale")]).text == "Quelle est la capitale")
        #expect(merged(base: "Quelle est", [final("la capitale"), final("du Japon ?")]).text == "Quelle est la capitale du Japon ?")
    }

    @Test("Pas de double espace quand le texte tapé se termine déjà par un espace ou un retour")
    func noDoubleSpace() {
        #expect(merged(base: "Quelle est ", [final("la capitale")]).text == "Quelle est la capitale")
        #expect(merged(base: "Ligne un\n", [final("ligne deux")]).text == "Ligne un\nligne deux")
    }

    @Test("Pas d'espace en tête quand le brouillon était vide")
    func noLeadingSpace() {
        #expect(merged(base: "", [final("Bonjour")]).text == "Bonjour")
    }

    @Test("Les espaces et retours en bordure d'un morceau sont retirés ; ceux du milieu restent")
    func edgesTrimmed() {
        #expect(merged([final("  Bonjour \n"), final(" tout le  monde ")]).text == "Bonjour tout le  monde")
    }

    @Test("Un morceau vide n'ajoute ni espace ni texte")
    func emptyChunks() {
        #expect(merged(base: "Salut", [volatile("")]).text == "Salut")
        #expect(merged(base: "Salut", [volatile("   ")]).text == "Salut")
        #expect(merged(base: "Salut", [final("")]).text == "Salut")
        #expect(merged([final("A"), final(""), final("B")]).text == "A B")
    }

    @Test("Un provisoire vide efface le provisoire précédent")
    func emptyVolatileClears() {
        #expect(merged([final("A"), volatile("bonjour"), volatile("")]).text == "A")
    }

    @Test("La partie dictée est lisible seule, sans le texte tapé")
    func dictatedTextAlone() {
        let result = merged(base: "Quelle est", [final("la capitale"), volatile("du Japon")])
        #expect(result.dictatedText == "la capitale du Japon")
        #expect(result.base == "Quelle est")
    }

    @Test("Appliquer un morceau renvoie une nouvelle valeur et ne change pas l'ancienne")
    func immutability() {
        let start = DictationDraftMerger(base: "A")
        let next = start.applying(final("B"))
        #expect(start.text == "A")
        #expect(next.text == "A B")
    }

    @Test("Les accents, emojis et caractères composés sont comptés par caractère")
    func unicode() {
        #expect(merged([final("Où est l'été ?")]).text == "Où est l'été ?")
        #expect(merged(base: "Salut", [final("🇫🇷")]).text == "Salut 🇫🇷")
    }

    // MARK: - Plafond (optionnel : aucune limite n'existe aujourd'hui dans la barre de saisie)

    @Test("Sans plafond, rien n'est coupé")
    func noLimit() {
        let long = String(repeating: "a", count: 5_000)
        #expect(merged([final(long)]).text.count == 5_000)
        #expect(!merged([final(long)]).isAtLimit)
    }

    @Test("Avec un plafond, le brouillon est coupé à ce nombre de caractères")
    func limitCuts() {
        let result = merged(maxLength: 10, [final("Bonjour tout le monde")])
        #expect(result.text == "Bonjour to")
        #expect(result.isAtLimit)
    }

    @Test("Un brouillon pile à la limite est signalé plein, sans être coupé")
    func limitExact() {
        let result = merged(maxLength: 7, [final("Bonjour")])
        #expect(result.text == "Bonjour")
        #expect(result.isAtLimit)
    }

    @Test("Le texte tapé n'est jamais coupé, même s'il dépasse déjà le plafond")
    func typedTextNeverCut() {
        let result = merged(base: "Un texte déjà long", maxLength: 5, [final("ajout")])
        #expect(result.text == "Un texte déjà long")
        #expect(result.isAtLimit)
    }

    @Test("Le plafond compte les caractères, pas les octets")
    func limitCountsCharacters() {
        let result = merged(maxLength: 3, [final("été oui")])
        #expect(result.text == "été")
    }

    @Test("Un morceau non final puis final avec plafond : le plafond s'applique sur le résultat")
    func limitWithVolatile() {
        let result = merged(base: "Ab", maxLength: 6, [volatile("cdefgh"), final("cdefghij")])
        #expect(result.text == "Ab cde")
    }

    // MARK: - Conversion depuis le résultat du système

    @Test("Un AttributedString devient un String simple")
    func attributedStringConversion() {
        var attributed = AttributedString("Bonjour tout le monde")
        attributed.inlinePresentationIntent = .emphasized
        let chunk = DictationChunk(attributed, isFinal: true)
        #expect(chunk == DictationChunk(text: "Bonjour tout le monde", isFinal: true))
    }
}
