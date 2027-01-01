//
//  FileAttachmentPresentation.swift
//  Triva
//
//  Découpé de FileAttachmentPicker.swift (K2, 25/11/2026) : déplacement pur, sans changement de code.
//

import Foundation

// MARK: - Présentation (logique pure, testable)

/// Note honnête d'une pièce jointe dont seul le début sera utilisé : ligne
/// courte pour la capsule, phrase complète pour VoiceOver et l'infobulle.
nonisolated struct FileAttachmentTruncationNote: Sendable, Equatable {
    let summary: String
    let detail: String
}

/// Textes de la rangée de pièces jointes. Messages FERMÉS : aucun ne recopie
/// `localizedDescription` ni le contenu d'un fichier (même principe que
/// `ChatViewModel.userFacingMessage(for:)`) ; seul le NOM choisi par
/// l'utilisateur est affiché, après nettoyage. Un PDF qui interdit la
/// copie ET l'extraction pour l'accessibilité est refusé avec `PDFCopyPolicy.refusalMessage`
/// (décision de Ben, 2026-11-17) ; les autres PDF à copie interdite sont lus sans message.
nonisolated enum FileAttachmentPresentation {
    static let pickerAccessibilityLabel = String(localized: "Joindre un fichier", comment: "Libellé VoiceOver du bouton trombone qui permet de joindre un fichier à la question.")
    static let pickerAccessibilityHint = String(localized: "PDF, Word, image, texte, Markdown, CSV ou JSON.", comment: "Indication VoiceOver du bouton trombone : liste des types de fichiers acceptés. PDF, Word, Markdown, CSV et JSON sont des noms de formats.")
    static let pickerHelpText = String(localized: "Joindre un fichier : PDF, Word, image, texte, Markdown, CSV ou JSON", comment: "Infobulle (Mac) du bouton trombone : action puis liste des types de fichiers acceptés. PDF, Word, Markdown, CSV et JSON sont des noms de formats.")
    static let dialogConfirmationLabel = String(localized: "Joindre", comment: "Verbe. Bouton de confirmation du panneau d'ouverture de fichiers (Mac) et libellé VoiceOver du menu trombone : joindre un fichier, une photo ou un contenu copié à la question.")
    static let trayAccessibilityLabel = String(localized: "Pièces jointes", comment: "Libellé VoiceOver de la rangée qui liste les fichiers joints à la question.")
    static let dismissNoticeLabel = String(localized: "Masquer ce message", comment: "Libellé VoiceOver du bouton qui ferme le message d'erreur ou d'information sous les pièces jointes.")
    static let pickerFailureMessage = String(localized: "Impossible d'ouvrir les fichiers choisis. Réessaie.", comment: "Message d'erreur quand le sélecteur de fichiers échoue.")
    static let unexpectedFailureMessage = String(localized: "Impossible de lire ce fichier.", comment: "Message d'erreur quand un fichier joint, déposé ou collé ne peut pas être lu.")
    static let alreadyAttachedMessage = String(localized: "Déjà joint à cette conversation.", comment: "Message affiché quand le même fichier est déjà joint à la conversation.")
    static let untitledFileName = String(localized: "Document sans nom", comment: "Nom affiché pour un fichier joint dont le nom est vide.")
    /// Menu du trombone (iPhone, iPad, iPhone Duo) : une entrée par provenance (textes validés par Ben le 2027-01-01).
    static let attachMenuFilesTitle = String(localized: "Fichiers…", comment: "Entrée du menu trombone (iPhone, iPad) : choisir un fichier dans l'app Fichiers.")
    static let attachMenuPhotosTitle = String(localized: "Photothèque…", comment: "Entrée du menu trombone (iPhone, iPad) : choisir une photo dans la photothèque (app Photos).")
    static let attachMenuPasteTitle = String(localized: "Coller", comment: "Entrée du menu trombone (iPhone, iPad) : coller le contenu du presse-papiers comme pièce jointe. Verbe.")
    static let attachMenuAccessibilityLabel = String(localized: "Joindre", comment: "Verbe. Bouton de confirmation du panneau d'ouverture de fichiers (Mac) et libellé VoiceOver du menu trombone : joindre un fichier, une photo ou un contenu copié à la question.")
    static let attachMenuAccessibilityHint = String(localized: "Fichiers, photos ou contenu copié.", comment: "Indication VoiceOver du menu trombone : ce qu'on peut joindre.")
    static let photosAccessibilityHint = String(localized: "Le texte de l'image est lu sur l'appareil ; l'image n'est jamais envoyée.", comment: "Indication VoiceOver de l'entrée Photothèque : la reconnaissance du texte de l'image se fait localement sur l'appareil et l'image n'est jamais envoyée.")
    /// Presse-papiers vide ou sans rien que Triva sache lire (validé par Ben le 2027-01-01).
    static let nothingToPasteMessage = String(localized: "Rien à coller : le presse-papiers est vide.", comment: "Message affiché quand on colle alors que le presse-papiers est vide ou ne contient rien que Triva sache lire.")
    /// Texte externe (Services, dépôt) coupé à la limite : information discrète (validé par Ben le 2027-01-01).
    static func truncatedTextMessage(limit: Int) -> String {
        // `String(limit)` et non `limit` : un entier interpolé dans une chaîne localisée reçoit le séparateur de
        // milliers de la langue (« 2 000 » en français), alors que le message a toujours écrit « 2000 ».
        let digits = String(limit)
        return String(localized: "Texte coupé aux \(digits) premiers caractères.", comment: "Information discrète quand un texte collé ou reçu est trop long ; %@ = nombre maximal de caractères gardés, déjà écrit en chiffres (par exemple 2000).")
    }

    /// Nom de capsule borné en caractères plutôt que par `.frame(maxWidth:)` :
    /// un `ScrollView` horizontal ne propose aucune largeur, le texte
    /// déborderait au lieu de se tronquer. 24 laissent voir une capsule et
    /// demie sur iPhone (signe qu'il y en a d'autres), 16 aux tailles
    /// d'accessibilité.
    static func maxNameLength(isAccessibilitySize: Bool) -> Int {
        isAccessibilitySize ? 16 : 24
    }

    /// Message du panneau d'ouverture (affiché par macOS, ignoré ailleurs).
    static func dialogMessage(remainingSlots: Int) -> String {
        let slots = max(1, remainingSlots)
        // Deux phrases entières plutôt qu'un morceau interpolé : l'ordre des mots change d'une langue à l'autre.
        if slots == 1 {
            return String(localized: "Choisis un document : PDF, Word, image, texte, Markdown, CSV ou JSON.", comment: "Message du panneau d'ouverture de fichiers (Mac) quand on peut encore joindre un seul document. PDF, Word, Markdown, CSV et JSON sont des noms de formats.")
        }
        return String(localized: "Choisis jusqu'à \(slots) documents : PDF, Word, image, texte, Markdown, CSV ou JSON.", comment: "Message du panneau d'ouverture de fichiers (Mac) ; %lld = nombre de documents qu'on peut encore joindre (au moins 2). PDF, Word, Markdown, CSV et JSON sont des noms de formats.")
    }

    /// Sans accord en nombre : la ligne au-dessus nomme le ou les fichiers.
    static func tooManyFilesMessage(limit: Int) -> String {
        String(localized: "Limite de \(limit) fichiers par conversation atteinte.", comment: "Message affiché quand on essaie de joindre trop de fichiers d'un coup ; %lld = nombre maximal de fichiers par conversation (toujours au moins 2).")
    }

    static func countLimitReachedMessage(limit: Int) -> String {
        String(localized: "Tu as déjà joint \(limit) fichiers, le maximum pour une conversation. Retire-en un pour en ajouter un autre.", comment: "Message affiché quand la limite de fichiers joints est atteinte ; %lld = nombre maximal de fichiers par conversation (toujours au moins 2).")
    }

    /// `nil` pour `CancellationError` (fichier retiré ou conversation vidée :
    /// pas un échec), texte fixe pour toute erreur inattendue.
    static func failureMessage(for error: any Error) -> String? {
        switch error {
        case is CancellationError: return nil
        case let extractionError as AttachmentExtractionError: return extractionError.userFacingMessage
        case let storeError as AttachmentStoreError: return storeError.userFacingMessage
        default: return unexpectedFailureMessage
        }
    }

    /// Fermer le sélecteur sans rien choisir n'est pas une erreur.
    static func isUserCancellation(_ error: any Error) -> Bool {
        (error as? CocoaError)?.code == .userCancelled
    }

    /// Marques bidirectionnelles (implicites, plongements, forçages, isolats) :
    /// elles affichent un nom dans un ordre trompeur, « rapport[U+202E]fdp.exe »
    /// se lisant « rapportexe.pdf ».
    private static let bidirectionalControlValues: Set<UInt32> = [
        0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069,
    ]
    private static let lineBreakingCategories: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]

    /// Nom sur UNE ligne : contrôles et sauts de ligne (un nom macOS peut en
    /// contenir) remplacés par une espace, marques bidirectionnelles retirées,
    /// blancs fusionnés. Le type vient toujours de l'extension réelle, jamais
    /// de ce nom nettoyé.
    static func displayName(for fileName: String) -> String {
        let space: Unicode.Scalar = " "
        var scalars = String.UnicodeScalarView()
        for scalar in fileName.unicodeScalars where !bidirectionalControlValues.contains(scalar.value) {
            scalars.append(lineBreakingCategories.contains(scalar.properties.generalCategory) ? space : scalar)
        }
        let collapsed = String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return collapsed.isEmpty ? untitledFileName : collapsed
    }

    /// Raccourcit au MILIEU, extension visible : « rapport-annue…-relue.pdf ».
    /// La fin de la base est gardée (un tiers de la place) : c'est souvent là
    /// que deux versions se distinguent (« …v2 »). Compte en `Character`, donc
    /// jamais d'accent coupé en deux. Extension ignorée au-delà de 8 caractères.
    static func shortenedName(_ name: String, maxLength: Int) -> String {
        let limit = max(8, maxLength)
        guard name.count > limit else { return name }
        let fileExtension = (name as NSString).pathExtension
        let keepsExtension = !fileExtension.isEmpty && fileExtension.count <= 8 && name.count > fileExtension.count + 1
        let suffix = keepsExtension ? "." + fileExtension : ""
        let stem = keepsExtension ? String(name.dropLast(fileExtension.count + 1)) : name
        let available = max(2, limit - suffix.count - 1)
        let tailCount = available / 3
        return String(stem.prefix(available - tailCount)) + "…" + String(stem.suffix(tailCount)) + suffix
    }

    /// Symbole sobre par format ; l'extension reste lisible dans le nom.
    static func symbolName(for kind: AttachmentKind) -> String {
        switch kind {
        case .pdf: return "doc.richtext"
        case .docx: return "text.document"
        case .plainText: return "doc.plaintext"
        case .markdown: return "doc.text"
        case .csv: return "tablecells"
        case .json: return "curlybraces"
        case .image: return "photo"
        }
    }

    /// Note CALCULÉE sur ce qui a réellement été lu, jamais « les 32
    /// premières pages » en dur : le budget de 185 000 caractères est PARTAGÉ
    /// par la conversation, un PDF joint après d'autres fichiers peut s'arrêter
    /// page 4. Dernière page lue = plus haute borne des fragments.
    static func truncationNote(for attachment: IndexedAttachment) -> FileAttachmentTruncationNote? {
        guard attachment.isTruncated else { return nil }
        guard attachment.kind == .pdf else {
            return FileAttachmentTruncationNote(summary: String(localized: "Début du fichier seulement", comment: "Résumé court (capsule) : seul le début d'un fichier non PDF sera lu."), detail: String(localized: "Seul le début de ce fichier sera utilisé pour répondre.", comment: "Phrase complète (VoiceOver, infobulle) : seul le début d'un fichier non PDF sera lu."))
        }
        let lastReadPage = attachment.chunks.compactMap { $0.pageRange?.upperBound }.max()
        guard let pageCount = attachment.pageCount, let lastReadPage else {
            return FileAttachmentTruncationNote(summary: String(localized: "Début du document seulement", comment: "Résumé court (capsule) : seul le début d'un PDF sera lu."), detail: String(localized: "Seul le début de ce document sera utilisé pour répondre.", comment: "Phrase complète (VoiceOver, infobulle) : seul le début d'un PDF sera lu."))
        }
        // Coupé au milieu de sa dernière page : seule la fin manque.
        guard lastReadPage < pageCount else {
            return FileAttachmentTruncationNote(summary: String(localized: "Fin du document non lue", comment: "Résumé court (capsule) : la fin d'un PDF n'a pas été lue (coupé au milieu de sa dernière page)."), detail: String(localized: "La fin de ce document ne sera pas utilisée pour répondre.", comment: "Phrase complète (VoiceOver, infobulle) : la fin d'un PDF n'a pas été lue."))
        }
        guard lastReadPage > 1 else {
            return FileAttachmentTruncationNote(summary: String(localized: "Page 1 sur \(pageCount) seulement", comment: "Résumé court (capsule) : seule la première page d'un PDF sera lue ; %lld = nombre total de pages."), detail: String(localized: "Seule la première page sur \(pageCount) sera utilisée pour répondre.", comment: "Phrase complète (VoiceOver, infobulle) : seule la première page d'un PDF sera lue ; %lld = nombre total de pages."))
        }
        return FileAttachmentTruncationNote(
            summary: String(localized: "Pages 1 à \(lastReadPage) sur \(pageCount) seulement", comment: "Résumé court (capsule) : seules les premières pages d'un PDF seront lues ; %1$lld = dernière page lue, %2$lld = nombre total de pages."),
            detail: String(localized: "Seules les pages 1 à \(lastReadPage) sur \(pageCount) seront utilisées pour répondre.", comment: "Phrase complète (VoiceOver, infobulle) : seules les premières pages d'un PDF seront lues ; %1$lld = dernière page lue, %2$lld = nombre total de pages.")
        )
    }

    static func joinedFileNames(_ fileNames: [String]) -> String {
        fileNames.map(displayName(for:)).joined(separator: ", ")
    }

    /// Capsule jointe (VoiceOver, infobulle macOS) : le nom, puis la troncature.
    static func attachedAccessibilityLabel(fileName: String, note: FileAttachmentTruncationNote?) -> String {
        appendingNote(note, to: displayName(for: fileName))
    }

    /// « Nom. Phrase de troncature » ; le nom seul quand il n'y a pas de note. Une seule chaîne pour que
    /// l'ordre et la ponctuation puissent changer d'une langue à l'autre.
    static func appendingNote(_ note: FileAttachmentTruncationNote?, to name: String) -> String {
        guard let note else { return name }
        return String(localized: "\(name). \(note.detail)", comment: "Libellé VoiceOver en deux phrases. Deux usages : (1) annonce d'un message sur des fichiers joints, %1$@ = noms des fichiers concernés et %2$@ = message ; (2) fichier joint partiellement lu, %1$@ = nom du fichier et %2$@ = phrase qui explique ce qui sera lu.")
    }

    static func attachedAnnouncement(for attachment: IndexedAttachment) -> String {
        let name = displayName(for: attachment.fileName)
        guard let note = truncationNote(for: attachment) else {
            return String(localized: "\(name) joint.", comment: "Annonce VoiceOver après l'ajout d'un fichier ; %@ = nom du fichier. « joint » = attaché à la question.")
        }
        return String(localized: "\(name) joint. \(note.detail)", comment: "Annonce VoiceOver après l'ajout d'un fichier partiellement lu ; %1$@ = nom du fichier, %2$@ = phrase qui explique ce qui sera lu. « joint » = attaché à la question.")
    }

    static func pendingAccessibilityLabel(fileName: String) -> String {
        String(localized: "\(displayName(for: fileName)), lecture en cours", comment: "Libellé VoiceOver d'un fichier en cours de lecture après son ajout ; %@ = nom du fichier.")
    }
    static func removeAccessibilityLabel(fileName: String) -> String {
        String(localized: "Retirer \(displayName(for: fileName))", comment: "Libellé VoiceOver du bouton qui retire un fichier joint ; %@ = nom du fichier.")
    }
    static func cancelAccessibilityLabel(fileName: String) -> String {
        String(localized: "Annuler l'ajout de \(displayName(for: fileName))", comment: "Libellé VoiceOver du bouton qui annule la lecture d'un fichier en cours d'ajout ; %@ = nom du fichier.")
    }

    static func announcement(for notice: FileAttachmentNotice) -> String {
        if notice.fileNames.isEmpty { return notice.message }
        return String(localized: "\(joinedFileNames(notice.fileNames)). \(notice.message)", comment: "Libellé VoiceOver en deux phrases. Deux usages : (1) annonce d'un message sur des fichiers joints, %1$@ = noms des fichiers concernés et %2$@ = message ; (2) fichier joint partiellement lu, %1$@ = nom du fichier et %2$@ = phrase qui explique ce qui sera lu.")
    }
}

// MARK: - Modèles d'affichage

/// Fichier choisi dont la lecture n'est pas terminée.
nonisolated struct PendingFileAttachment: Sendable, Equatable, Identifiable {
    let id: UUID
    let fileName: String
}

/// Message sous les capsules : fichiers concernés (aucun pour un échec du
/// sélecteur lui-même) et texte fermé.
nonisolated struct FileAttachmentNotice: Sendable, Equatable, Identifiable {
    /// Avertissement (refus, échec) ou simple information (texte coupé : rien n'a échoué), montrée plus discrètement.
    enum Style: Sendable, Equatable {
        case warning
        case information
    }

    let id = UUID()
    let fileNames: [String]
    let message: String
    var style: Style = .warning
}
