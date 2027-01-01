//
//  AttachmentExtractionError.swift
//  Triva
//
//  Created by ben podrojsky on 29/09/2026.
//

import Foundation

/// Échec de lecture d'une pièce jointe. Motifs FERMÉS, sans texte libre :
/// aucun cas ne transporte de contenu issu du fichier, donc rien de ce que
/// contient un document ne peut ressortir tel quel dans un message d'erreur
/// affiché (même principe que `SearchWidgetFailure`).
///
/// Le seul libre-texte, `fileExtension`, vient du NOM choisi par
/// l'utilisateur, pas du contenu ; il sert au diagnostic et aux tests, et
/// n'est volontairement pas repris dans `userFacingMessage`.
nonisolated enum AttachmentExtractionError: Error, Sendable, Equatable {
    /// Type hors liste (`AttachmentKind`) : DOCX, image, HTML, archive…
    case unsupportedFileType(fileExtension: String)
    /// Fichier introuvable, illisible, accès refusé par le bac à sable, ou
    /// coordination de fichier en échec (voir `extract(from:characterLimit:)`).
    case fileUnreadable
    /// Fichier texte au-delà de `maxTextFileByteCount`.
    case fileTooLarge(byteCount: Int, maximumByteCount: Int)
    /// Zéro octet, ou uniquement des blancs une fois décodé.
    case emptyFile
    /// Fichier « texte » qui contient en réalité du binaire (image renommée
    /// en `.txt`, par exemple).
    case binaryContent
    /// Aucun décodage n'a abouti. En pratique inatteignable sans marque
    /// d'ordre des octets (le repli Latin-1 accepte toute suite d'octets),
    /// mais une marque UTF-8/UTF-16/UTF-32 suivie d'octets invalides y mène.
    case undecodableText
    /// `PDFKit` refuse le document : fichier corrompu, tronqué, ou pas un PDF.
    case invalidPDF
    /// PDF chiffré avec mot de passe d'ouverture.
    case passwordProtectedPDF
    /// PDF dont l'auteur interdit la copie du texte ET son extraction pour l'accessibilité
    /// (`allowsCopying == false` et `allowsContentAccessibility == false`) : jamais lu, avec
    /// aucun moteur (décision de Ben, 2026-11-17 ; CPI L331-5 — À FAIRE VALIDER PAR UN JURISTE).
    case copyProtectedPDF
    /// PDF lisible mais sans couche texte : document scanné, ou pages
    /// composées uniquement d'images.
    case noExtractableText(pageCount: Int)
    /// Octets qui ne sont pas une image lisible (fichier tronqué, renommé…).
    case invalidImage
    /// Image au-delà de `maxImageByteCount`.
    case imageTooLarge(byteCount: Int, maximumByteCount: Int)
    /// Image dont les dimensions dépassent `maxImagePixelCount` : quelques Mo de PNG ou de GIF peuvent se
    /// décoder en plusieurs Go de pixels (bombe de décompression), que Vision ne doit jamais recevoir.
    case imageDimensionsTooLarge
    /// Image lue, aucun texte reconnu, et l'appareil ne peut pas décrire d'image (non compatible avec Apple
    /// Intelligence, ou modèle sans lecture d'image).
    case noTextInImage
    /// Image sans texte reconnu, Apple Intelligence désactivée : l'activer permettrait de décrire la photo (W31).
    case noTextInImageAppleIntelligenceOff
    /// Image sans texte reconnu, Apple Intelligence encore en préparation (modèle en téléchargement) (W31).
    case noTextInImageModelNotReady
    /// Image sans texte reconnu, et le modèle sur l'appareil n'a pas su la décrire (garde-fous, refus, délai) (W31).
    case imageNotUnderstood
    /// Faux .docx ou .docx abîmé : pas une archive ZIP, tronquée, XML invalide, sans corps, déclaration de type de
    /// document (entités), entrée plus longue que annoncée, nom d'entrée piégé ou en double.
    case invalidDocx
    /// Document Word protégé par un mot de passe (conteneur OLE2 chiffré) OU ancien format `.doc` : même en-tête
    /// binaire, donc un seul message qui couvre les deux cas.
    case protectedOrLegacyWord
    /// Taille décompressée, nombre d'entrées ou durée de lecture au-delà des plafonds (bombe de décompression).
    case docxTooLarge
    /// Document Word lisible, sans aucun texte (pages d'images seulement).
    case noTextInDocument

    /// Message court en français, tutoiement, sans jargon, prêt pour l'UI.
    /// Aucune interpolation de donnée issue du fichier (seule la limite de
    /// taille, une constante de l'app, est affichée).
    var userFacingMessage: String {
        switch self {
        case .unsupportedFileType:
            // Un seul message pour tous les chemins (sélecteur, dépôt, collage, partage) : celui du dépôt.
            return DropRefusal.unsupportedTypeMessage
        case .fileUnreadable:
            return String(
                localized: "Impossible d'ouvrir ce fichier. Vérifie qu'il est disponible sur l'appareil, puis réessaie.",
                comment: "Message d'erreur quand un fichier joint ne peut pas être ouvert. Tutoiement voulu."
            )
        case let .fileTooLarge(_, maximumByteCount):
            let megabytes = max(1, maximumByteCount / (1_024 * 1_024))
            return String(
                localized: "Ce fichier est trop volumineux : \(megabytes) Mo maximum pour un fichier texte.",
                comment: "Message d'erreur quand un fichier texte joint dépasse la taille maximale. L'espace réservé est la taille maximale en mégaoctets (nombre entier)."
            )
        case .emptyFile:
            return String(localized: "Ce fichier est vide.", comment: "Message d'erreur quand un fichier joint ne contient aucun octet.")
        case .binaryContent:
            return String(localized: "Ce fichier ne contient pas de texte lisible.", comment: "Message d'erreur quand un fichier joint est binaire et ne contient pas de texte.")
        case .undecodableText:
            return String(localized: "Impossible de décoder le texte de ce fichier.", comment: "Message d'erreur quand l'encodage du texte d'un fichier joint n'est pas reconnu.")
        case .invalidPDF:
            return String(localized: "Ce PDF est illisible ou endommagé.", comment: "Message d'erreur quand un PDF joint est corrompu.")
        case .passwordProtectedPDF:
            return String(
                localized: "Ce PDF est protégé par un mot de passe. Retire la protection, puis joins-le à nouveau.",
                comment: "Message d'erreur quand un PDF joint est protégé par un mot de passe. Tutoiement voulu."
            )
        case .copyProtectedPDF:
            // Validé par Ben le 2026-11-18 (texte légal)
            return PDFCopyPolicy.refusalMessage
        case .noExtractableText:
            return String(
                localized: "Ce PDF ne contient aucun texte sélectionnable. C'est sans doute un document scanné.",
                comment: "Message d'erreur quand un PDF joint n'a pas de texte extractible (document scanné)."
            )
        case .invalidImage:
            return String(localized: "Cette image est illisible ou endommagée.", comment: "Message d'erreur quand une image jointe est corrompue.")
        case let .imageTooLarge(_, maximumByteCount):
            let megabytes = max(1, maximumByteCount / (1_024 * 1_024))
            return String(
                localized: "Cette image est trop volumineuse : \(megabytes) Mo maximum.",
                comment: "Message d'erreur quand une image jointe dépasse la taille maximale. L'espace réservé est la taille maximale en mégaoctets (nombre entier)."
            )
        case .imageDimensionsTooLarge:
            // Validé par Ben le 2027-01-01.
            return String(
                localized: "Cette image est trop grande (en pixels). Réduis-la, puis joins-la à nouveau.",
                comment: "Message d'erreur quand les dimensions en pixels d'une image jointe dépassent la limite. Tutoiement voulu."
            )
        // W31 : validé par Ben le 2027-01-01.
        case .noTextInImage:
            return String(
                localized: "Triva lit le texte des images, et celle-ci n'en contient pas.",
                comment: "Message d'erreur : une image jointe ne contient aucun texte, et l'appareil ne peut pas décrire les photos (pas d'Apple Intelligence)."
            )
        case .noTextInImageAppleIntelligenceOff:
            return String(
                localized: "Triva lit le texte des images, et celle-ci n'en contient pas. Active Apple Intelligence dans les réglages de ton appareil pour que Triva comprenne aussi les photos.",
                comment: "Message d'erreur : une image jointe ne contient aucun texte et Apple Intelligence est désactivée ; l'activer permettrait de décrire les photos. « réglages de ton appareil » = réglages du système, pas ceux de Triva. Tutoiement voulu."
            )
        case .noTextInImageModelNotReady:
            return String(
                localized: "Triva lit le texte des images, et celle-ci n'en contient pas. Apple Intelligence se prépare encore sur cet appareil : réessaie dans quelques minutes pour que Triva comprenne aussi cette photo.",
                comment: "Message d'erreur : une image jointe ne contient aucun texte et le modèle d'Apple Intelligence est encore en téléchargement. Tutoiement voulu."
            )
        case .imageNotUnderstood:
            return String(
                localized: "Triva n'a pas réussi à décrire cette image, et elle ne contient aucun texte. Essaie avec une autre image.",
                comment: "Message d'erreur : Apple Intelligence n'a pas pu décrire une image jointe (refus, délai dépassé) et l'image ne contient aucun texte. Tutoiement voulu."
            )
        // Textes de la mission W : validés par Ben le 2027-01-01.
        case .invalidDocx:
            return String(localized: "Ce document Word est illisible ou endommagé.", comment: "Message d'erreur quand un document Word (.docx) joint est corrompu.")
        case .protectedOrLegacyWord:
            return String(
                localized: "Ce document Word est protégé par un mot de passe ou dans un ancien format. Retire la protection ou enregistre-le au format .docx, puis joins-le à nouveau.",
                comment: "Message d'erreur quand un document Word joint est protégé par mot de passe ou au format ancien (.doc). Tutoiement voulu."
            )
        case .docxTooLarge:
            return String(localized: "Ce document Word est trop volumineux ou trop complexe pour être lu.", comment: "Message d'erreur quand un document Word joint dépasse les limites de lecture.")
        case .noTextInDocument:
            return String(localized: "Ce document Word ne contient aucun texte.", comment: "Message d'erreur quand un document Word joint n'a aucun texte (pages d'images seulement).")
        }
    }
}

/// Politique des PDF à copie interdite (décision FINALE de Ben, 2026-11-17 ; CPI L331-5 et
/// L335-3-1 — À FAIRE VALIDER PAR UN JURISTE). `PDFDocument.allowsContentAccessibility`
/// (PDFKit, PDFDocument.h : « Extract content, but only for the purpose of accessibility ») :
/// un PDF qui interdit la copie n'est lu que s'il autorise cette extraction.
nonisolated enum PDFCopyPolicy {
    /// Vrai si le texte du PDF peut être extrait.
    static func allowsReading(allowsCopying: Bool, allowsContentAccessibility: Bool) -> Bool {
        allowsCopying || allowsContentAccessibility
    }

    /// Validé par Ben le 2026-11-18 (texte légal)
    static let refusalMessage = String(
        localized: "Ce PDF interdit la copie de son texte : Triva ne peut pas le lire.",
        comment: "LÉGAL — Message de refus quand un PDF interdit la copie de son texte (droit d'auteur, mesure technique de protection)."
    )
}
