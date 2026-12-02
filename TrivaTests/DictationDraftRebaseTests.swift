//
//  DictationDraftRebaseTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C) : l'utilisateur retouche le texte PENDANT la dictée. La fusion repart du texte retouché,
//  sans coller le morceau provisoire en double.
//

import Testing
@testable import Triva

@Suite("Dictée : retouche pendant l'écoute")
struct DictationDraftRebaseTests {

    private func merger(base: String = "", finals: [String] = [], volatile: String? = nil) -> DictationDraftMerger {
        var merger = DictationDraftMerger(base: base)
        for text in finals { merger = merger.applying(DictationChunk(text: text, isFinal: true)) }
        if let volatile { merger = merger.applying(DictationChunk(text: volatile, isFinal: false)) }
        return merger
    }

    @Test("Retouche AVANT le provisoire : le provisoire est gardé et sera remplacé, pas doublé")
    func editBeforeVolatileKeepsVolatileReplaceable() {
        let before = merger(base: "Dis moi", volatile: "ce qui se passe")
        #expect(before.text == "Dis moi ce qui se passe")
        let rebased = before.rebased(onEditedText: "Dis-moi ce qui se passe")
        // Le provisoire suivant (la même phrase, révisée) remplace l'ancien.
        let next = rebased.applying(DictationChunk(text: "ce qui se passe ici", isFinal: false))
        #expect(next.text == "Dis-moi ce qui se passe ici")
    }

    @Test("Retouche AVANT le provisoire, puis le final de la même phrase : une seule copie")
    func finalAfterEditIsNotDuplicated() {
        let rebased = merger(base: "Alors", finals: ["bonjour"], volatile: "tout le monde")
            .rebased(onEditedText: "Alors, bonjour tout le monde")
        let next = rebased.applying(DictationChunk(text: "tout le monde.", isFinal: true))
        #expect(next.text == "Alors, bonjour tout le monde.")
    }

    @Test("Retouche DANS le provisoire : le provisoire est abandonné, le texte retouché devient la base")
    func editInsideVolatileDropsVolatile() {
        let rebased = merger(base: "Salut", volatile: "ça va bien").rebased(onEditedText: "Salut ça vas")
        #expect(rebased.volatile.isEmpty)
        #expect(rebased.base == "Salut ça vas")
        #expect(rebased.text == "Salut ça vas")
    }

    @Test("Champ vidé : base vide, plus de provisoire")
    func clearedFieldStartsOver() {
        let rebased = merger(base: "Avant", finals: ["un"], volatile: "deux").rebased(onEditedText: "")
        #expect(rebased.base.isEmpty)
        #expect(rebased.text.isEmpty)
        let next = rebased.applying(DictationChunk(text: "trois", isFinal: false))
        #expect(next.text == "trois")
    }

    @Test("Provisoire vide : le texte retouché devient simplement la base")
    func emptyVolatile() {
        let rebased = merger(base: "Bonjour", finals: ["à tous"]).rebased(onEditedText: "Bonjour à tous !")
        #expect(rebased.base == "Bonjour à tous !")
        #expect(rebased.finals.isEmpty)
        let next = rebased.applying(DictationChunk(text: "et à toutes", isFinal: true))
        #expect(next.text == "Bonjour à tous ! et à toutes")
    }

    @Test("Les finaux déjà écrits passent dans la base : ils ne reviennent pas")
    func finalsMoveIntoBase() {
        let rebased = merger(base: "", finals: ["un", "deux"]).rebased(onEditedText: "un deux modifié")
        #expect(rebased.finals.isEmpty)
        #expect(rebased.dictatedText.isEmpty)
        #expect(rebased.text == "un deux modifié")
    }

    @Test("Le plafond de longueur est conservé")
    func keepsMaxLength() {
        let capped = DictationDraftMerger(base: "", maxLength: 5).applying(DictationChunk(text: "abc", isFinal: true))
        #expect(capped.rebased(onEditedText: "abc").maxLength == 5)
    }

    @Test("Le provisoire est reconnu même quand la retouche laisse une espace avant lui")
    func trailingSpaceBeforeVolatile() {
        let rebased = merger(base: "Oui", volatile: "bien sûr").rebased(onEditedText: "Oui, vraiment bien sûr")
        #expect(rebased.volatile == "bien sûr")
        #expect(rebased.base == "Oui, vraiment ")
    }
}
