//
//  ImageRecognitionPreparationPresentation.swift
//  Triva
//
//  W4-V : le texte de la capsule d'une image jointe pendant la préparation de la lecture (textes validés par Ben le 2027-01-01).
//

import Foundation

nonisolated enum ImageRecognitionPreparationPresentation {
    /// Ligne courte de la capsule (comme « Début du document seulement »).
    static let summary = String(
        localized: "Préparation de la lecture d'image",
        comment: "Ligne courte sur la pièce jointe d'une image, pendant la préparation de la reconnaissance du texte."
    )
    /// Phrase complète pour VoiceOver et l'infobulle Mac : honnête sur la cause, la durée et ce qu'on peut faire.
    static let detail = String(
        localized: "Première lecture d'image : Triva prépare la reconnaissance du texte, cela peut prendre un moment. Tu peux continuer à écrire ou annuler.",
        comment: "Phrase complète lue par VoiceOver et affichée en infobulle pendant la préparation de la lecture d'image. Tutoiement voulu."
    )

    /// La note à montrer sur la capsule d'un fichier en cours de lecture : seulement pour une IMAGE, et seulement tant que
    /// la préparation tourne. `nil` sinon (un PDF en file n'a rien à voir avec cette attente).
    static func note(forFileName fileName: String, isPreparing: Bool) -> FileAttachmentTruncationNote? {
        guard isPreparing, AttachmentKind(fileName: fileName) == .image else { return nil }
        return FileAttachmentTruncationNote(summary: summary, detail: detail)
    }
}
