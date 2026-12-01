//
//  DictationDraftMerger.swift
//  Triva
//
//  Spec 2.7 (voix), §2 : fusion du texte dicté avec le texte déjà tapé. Valeur immuable :
//  `applying(_:)` renvoie une nouvelle fusion.
//

import Foundation

nonisolated struct DictationDraftMerger: Equatable, Sendable {

    /// Texte déjà présent dans la barre avant la dictée. Jamais modifié, jamais coupé.
    let base: String
    /// Plafond optionnel de la longueur du brouillon, en caractères. `nil` : aucun
    /// (aucune limite n'existe aujourd'hui dans `ChatComposerView`).
    let maxLength: Int?
    /// Morceaux finaux accumulés (séparés par un espace).
    let finals: String
    /// Morceau provisoire en cours, remplacé à chaque résultat.
    let volatile: String

    init(base: String, maxLength: Int? = nil) {
        self.init(base: base, maxLength: maxLength, finals: "", volatile: "")
    }

    private init(base: String, maxLength: Int?, finals: String, volatile: String) {
        self.base = base
        self.maxLength = maxLength
        self.finals = finals
        self.volatile = volatile
    }

    /// Une nouvelle fusion avec ce morceau : un final s'ajoute aux finaux et efface le provisoire ;
    /// un provisoire remplace le précédent.
    func applying(_ chunk: DictationChunk) -> DictationDraftMerger {
        let text = chunk.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if chunk.isFinal {
            return DictationDraftMerger(base: base, maxLength: maxLength, finals: Self.join(finals, text), volatile: "")
        }
        return DictationDraftMerger(base: base, maxLength: maxLength, finals: finals, volatile: text)
    }

    /// Seulement ce qui a été dicté (finaux puis provisoire).
    var dictatedText: String { Self.join(finals, volatile) }

    /// Le brouillon complet, plafonné s'il y a un plafond.
    var text: String {
        let full = uncappedText
        guard let maxLength, full.count > maxLength else { return full }
        // Le texte tapé n'est jamais coupé, même s'il dépasse déjà le plafond.
        guard base.count < maxLength else { return base }
        return String(full.prefix(maxLength))
    }

    /// Vrai quand le brouillon a atteint (ou dépasserait) le plafond.
    var isAtLimit: Bool {
        guard let maxLength else { return false }
        return uncappedText.count >= maxLength
    }

    // MARK: - Interne

    private var uncappedText: String {
        let dictated = dictatedText
        guard !dictated.isEmpty else { return base }
        guard let last = base.last else { return dictated }
        return last.isWhitespace ? base + dictated : base + " " + dictated
    }

    private static func join(_ first: String, _ second: String) -> String {
        if first.isEmpty { return second }
        if second.isEmpty { return first }
        return first + " " + second
    }
}
