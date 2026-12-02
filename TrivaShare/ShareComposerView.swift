//
//  ShareComposerView.swift
//  TrivaShare
//
//  Chantier 2.1 (mission E) : la feuille « Rechercher avec Triva ». Composants système seulement (DESIGN.md : pas de
//  fond forcé, couleurs sémantiques, grille d'espacement, aucun emoji, SF Symbols), pas d'aperçu décodé d'une image :
//  une extension a très peu de mémoire.
//

import SwiftUI

struct ShareComposerView: View {
    @Bindable var model: ShareComposerModel
    let onCancel: () -> Void
    let onDone: () -> Void

    @FocusState private var isQuestionFocused: Bool

    // Deux `String` (et non un ternaire de littéraux, qui ne serait pas traduit) : une chaîne passée à `TextField` est
    // affichée telle quelle, elle est donc traduite ici, à la source.
    private static let questionPrompt = String(localized: "Ta question", comment: "Texte indicatif du champ où la personne écrit sa question dans la feuille de partage, quand rien d'autre n'est partagé qu'un texte ou une page.")
    private static let optionalQuestionPrompt = String(localized: "Ta question (facultatif)", comment: "Texte indicatif du champ de question dans la feuille de partage quand un fichier est partagé : écrire une question est facultatif, le fichier suffit.")

    var body: some View {
        NavigationStack {
            content
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .navigationTitle(Text("Rechercher avec Triva", comment: "Titre de la feuille de partage de Triva : la personne partage un texte, une page web, un PDF ou une image, pour en faire une question. « Triva » est le nom de l'app et ne se traduit pas."))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .task { await model.load() }
    }

    // MARK: Contenu

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading, .saving:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready:
            // Très grande taille de texte : la feuille défile au lieu d'être coupée.
            ScrollView { composer }
        case .done(let message):
            ScrollView { ShareMessageView(systemImage: "checkmark.circle", message: message) }
        case .failed(let message):
            ScrollView { ShareMessageView(systemImage: "exclamationmark.circle", message: message) }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let file = model.file {
                ShareFileRow(file: file)
            }
            TextField(
                model.file == nil ? Self.questionPrompt : Self.optionalQuestionPrompt,
                text: $model.question,
                axis: .vertical
            )
            .lineLimit(3...8)
            .focused($isQuestionFocused)
            .textFieldStyle(.roundedBorder)
            if model.file != nil {
                Text("Rien n'est envoyé : le fichier sera joint dans Triva, à toi de valider.", comment: "Note sous le champ de question de la feuille de partage quand un fichier est partagé : rien ne part tant que la personne n'a pas validé dans l'app Triva. « Triva » est le nom de l'app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 16)
        .onAppear { isQuestionFocused = model.file == nil }
    }

    // MARK: Barre d'outils

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        switch model.phase {
        case .done, .failed:
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Terminé", comment: "Bouton de la feuille de partage qui la ferme une fois le message de confirmation ou d'erreur lu."), action: onDone)
            }
        default:
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(ShareMessages.addButtonTitle) { Task { await model.send() } }
                    .disabled(!model.canSend)
            }
        }
    }
}

/// Message de confirmation ou d'erreur : un symbole et une phrase, sans décor.
private struct ShareMessageView: View {
    let systemImage: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(message)
                .font(.body)
        }
        .padding(.top, 24)
    }
}

/// Le fichier partagé : son nom, son type et sa taille. Aucun aperçu (mémoire de l'extension).
private struct ShareFileRow: View {
    let file: StagedShareFile

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: file.type.isImage ? "photo" : "doc")
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(file.displayName)
                    .font(.body)
                    .lineLimit(2)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let size = file.byteCount.formatted(.byteCount(style: .file))
        // i18n: « · » est un séparateur universel, volontairement hors du catalogue ; la taille suit la langue du système.
        return "\(file.type.kindLabel) · \(size)"
    }
}
