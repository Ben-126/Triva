//
//  ShareComposerModel.swift
//  TrivaShared
//
//  Chantier 2.1 (mission E) : le modèle de la feuille « Rechercher avec Triva ». Placé dans `TrivaShared` pour être
//  TESTÉ (la vue de l'extension reste mince). Il lit le partage, propose la question, puis écrit dans la boîte de
//  l'App Group au bouton « Ajouter à Triva ». Rien ne part ailleurs : l'extension ne fait pas de réseau, ne lance
//  aucune recherche, et ne peut pas ouvrir l'app (limite Apple) : c'est l'app qui vient chercher (mission E, consommateur).
//

import Foundation
import Observation

/// Les textes de la feuille (validés par Ben le 2027-01-01). Le premier et le dernier de la confirmation viennent de la spec 2.1 §4.6.
nonisolated enum ShareMessages {
    /// Le bouton de la feuille. « Ajouter » et non « Envoyer » : rien ne part, la question et le fichier attendent dans
    /// Triva (décision de Ben, 25/11).
    static let addButtonTitle = String(localized: "Ajouter à Triva", table: "Shared", comment: "Bouton de la feuille de partage : dépose la question ou le fichier dans Triva. Rien n'est envoyé ni recherché à ce moment-là, « Ajouter » et non « Envoyer ».")
    static let unreadable = String(localized: "Triva n'a pas pu lire ce contenu.", table: "Shared", comment: "Erreur de la feuille de partage : le contenu partagé est illisible.")
    static let unsupportedFile = String(localized: "Triva ne lit pas ce type de fichier.", table: "Shared", comment: "Erreur de la feuille de partage : le fichier partagé n'est ni un PDF, ni un document Word, ni une image.")
    static let tooLarge = String(localized: "Ce fichier est trop volumineux pour être joint.", table: "Shared", comment: "Erreur de la feuille de partage : le fichier dépasse la taille maximale acceptée.")
    static let cannotSave = String(localized: "Triva n'a pas pu recevoir ce contenu. Ouvre Triva une fois, puis réessaie.", table: "Shared", comment: "Erreur de la feuille de partage : le contenu n'a pas pu être déposé dans Triva (le dossier partagé avec l'app est indisponible).")

    static func confirmation(hasFile: Bool, hasQuestion: Bool) -> String {
        switch (hasFile, hasQuestion) {
        case (false, _):
            String(localized: "C'est prêt. Ouvre Triva : ta question t'attend dans la barre de saisie.", table: "Shared", comment: "Confirmation de la feuille de partage : seule une question a été déposée dans Triva.")
        case (true, false):
            String(localized: "C'est prêt. Ouvre Triva : ton fichier t'attend dans la barre de saisie.", table: "Shared", comment: "Confirmation de la feuille de partage : seul un fichier a été déposé dans Triva.")
        case (true, true):
            String(localized: "C'est prêt. Ouvre Triva : ton fichier et ta question t'attendent dans la barre de saisie.", table: "Shared", comment: "Confirmation de la feuille de partage : un fichier et une question ont été déposés dans Triva.")
        }
    }

    static func message(for error: ShareReadError) -> String {
        switch error {
        case .nothingReadable: unreadable
        case .unsupportedFile: unsupportedFile
        case .tooLarge: tooLarge
        }
    }
}

@MainActor
@Observable
final class ShareComposerModel {
    enum Phase: Equatable {
        case loading
        case ready
        case saving
        /// Écrit dans la boîte ; le texte est la confirmation à afficher.
        case done(String)
        case failed(String)
    }

    /// La question, modifiable. Préremplie par le partage (texte tel quel, titre de la page, sinon son adresse).
    var question: String = ""
    private(set) var phase: Phase = .loading
    /// Le fichier partagé (PDF ou image), copié dans le dossier de travail de l'extension.
    private(set) var file: StagedShareFile?

    /// Fin de la question proposée quand elle a été coupée : tant que la question envoyée la contient, la suite
    /// manque toujours (question retouchée comprise) ; remplacée par une autre, il n'y a plus rien à annoncer.
    @ObservationIgnored private var truncatedEnding: String?
    private static let truncatedEndingLength = 40

    @ObservationIgnored private let items: [NSExtensionItem]
    @ObservationIgnored private let stagingDirectory: URL
    @ObservationIgnored private let inbox: () -> SharedInbox?

    /// - Parameter inbox: fabrique de la boîte de l'App Group (`nil` : groupe indisponible).
    init(items: [NSExtensionItem], stagingDirectory: URL, inbox: @escaping () -> SharedInbox?) {
        self.items = items
        self.stagingDirectory = stagingDirectory
        self.inbox = inbox
    }

    /// Un fichier suffit (la question est alors facultative) ; sinon il faut une question lisible.
    var canSend: Bool {
        guard phase == .ready else { return false }
        return file != nil || ExternalQuerySanitizer.sanitize(question) != nil
    }

    // MARK: - Actions

    func load() async {
        do {
            let content = try await ShareItemReader.read(items, stagingDirectory: stagingDirectory)
            if case .file(let staged) = content { file = staged }
            question = content.suggestedQuestion ?? ""
            truncatedEnding = content.suggestedQuestionWasTruncated ? String(question.suffix(Self.truncatedEndingLength)) : nil
            phase = .ready
        } catch let error as ShareReadError {
            ShareItemReader.clearStaging(at: stagingDirectory)
            phase = .failed(ShareMessages.message(for: error))
        } catch {
            ShareItemReader.clearStaging(at: stagingDirectory)
            phase = .failed(ShareMessages.unreadable)
        }
    }

    /// « Ajouter à Triva » : écrit dans la boîte. Sans effet si une écriture est déjà en cours ou terminée.
    ///
    /// La copie d'un gros PDF se fait HORS du thread principal : la feuille affiche son état « en cours » au lieu de se figer.
    func send() async {
        guard canSend else { return }
        phase = .saving
        defer { ShareItemReader.clearStaging(at: stagingDirectory) }
        guard let inbox = inbox() else {
            phase = .failed(ShareMessages.cannotSave)
            return
        }
        do {
            let entry = try await Self.write(
                to: inbox,
                text: question,
                fileAt: file?.url,
                displayName: file?.displayName,
                textWasAlreadyTruncated: truncatedEnding.map { question.contains($0) } ?? false
            )
            // Prévient l'app si elle est déjà au premier plan (sinon elle reprendra au prochain passage).
            ShareInboxSignal.post()
            phase = .done(ShareMessages.confirmation(hasFile: entry.file != nil, hasQuestion: entry.text != nil))
        } catch SharedInbox.Failure.tooLarge {
            phase = .failed(ShareMessages.tooLarge)
        } catch SharedInbox.Failure.unsupportedFile {
            phase = .failed(ShareMessages.unsupportedFile)
        } catch {
            phase = .failed(ShareMessages.cannotSave)
        }
    }

    @concurrent
    private static func write(
        to inbox: SharedInbox,
        text: String,
        fileAt source: URL?,
        displayName: String?,
        textWasAlreadyTruncated: Bool
    ) async throws -> SharedInboxEntry {
        try inbox.add(text: text, fileAt: source, displayName: displayName, textWasAlreadyTruncated: textWasAlreadyTruncated)
    }

    /// « Annuler » : rien n'est gardé, le dossier de travail est effacé.
    func cancel() {
        ShareItemReader.clearStaging(at: stagingDirectory)
    }

    /// Fin de la feuille (après la confirmation) : même nettoyage, par prudence.
    func finish() {
        ShareItemReader.clearStaging(at: stagingDirectory)
    }
}
