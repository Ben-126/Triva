//
//  DictationDraftRebase.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §2 : si l'utilisateur retouche le texte PENDANT la dictée, la fusion repart de son
//  texte. Le morceau provisoire affiché fait déjà partie du texte retouché, et le provisoire suivant le renverrait en
//  entier : on le garde séparé (il sera remplacé, pas collé en double) quand il est toujours à la fin du texte, on
//  l'abandonne sinon (retouche à l'intérieur). Fonction pure, sans toucher au fichier de la mission A.
//

import Foundation

extension DictationDraftMerger {

    /// Nouvelle fusion pour `edited`, le texte tel que l'utilisateur vient de le laisser dans le champ.
    nonisolated func rebased(onEditedText edited: String) -> DictationDraftMerger {
        let pending = volatile
        guard !pending.isEmpty, edited.hasSuffix(pending) else {
            return DictationDraftMerger(base: edited, maxLength: maxLength)
        }
        let base = String(edited.dropLast(pending.count))
        return DictationDraftMerger(base: base, maxLength: maxLength)
            .applying(DictationChunk(text: pending, isFinal: false))
    }
}
