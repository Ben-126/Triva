//
//  MLXModelSelectionView.swift
//  Triva
//
//  Created by ben podrojsky on 27/08/2026.
//

import SwiftUI

/// Écran de choix d'un modèle MLX (0.5) : 3 cartes (recommandé / plus
/// performant-plus lent / plus rapide-moins performant) calculées à partir de
/// la capacité/vitesse détectée de l'appareil, + liste complète dépliable.
/// Le modèle choisi passe toujours par un téléchargement annulable avec
/// progression, puis un mode essai (1-2 questions) avant validation.
struct MLXModelSelectionView: View {
    private let catalog: [MLXModelCatalogEntry]
    private let recommendation: MLXModelRecommendation?
    @State private var coordinator: MLXModelSelectionCoordinator
    @State private var showingFullCatalog = false
    /// Dernier palier de progression (0/25/50/75/100) déjà annoncé à
    /// VoiceOver pour le téléchargement en cours — évite de reposter une
    /// annonce à chaque tick de `fractionCompleted` (potentiellement des
    /// dizaines par seconde), voir `handlePhaseChange`.
    @State private var lastAnnouncedProgressMilestone = 0

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss

    /// Largeur de contenu plafonnée en `regular` (iPad/Mac) — même principe
    /// que `AIEngineSelectionView.contentMaxWidth` / `ChatView.contentMaxWidth`,
    /// pour que cet écran garde la même largeur que celui qui le précède dans
    /// l'onboarding et n'étire pas ses cartes bord à bord sur un grand écran.
    private var contentMaxWidth: CGFloat? {
        horizontalSizeClass == .regular ? 640 : nil
    }

    /// `pool` : le modèle MLX partagé de l'app (`TrivaSharedStores.mlxProviderPool`). L'essai y passe : même
    /// file que les réponses des fenêtres, et jamais d'éviction d'un modèle qu'une fenêtre utilise.
    init(
        pool: MLXProviderPool,
        capabilityProvider: any MLXDeviceCapabilityProviding = SystemMLXDeviceCapabilityProvider(),
        onValidated: @escaping (MLXModelCatalogEntry) -> Void
    ) {
        let loadedCatalog = (try? MLXModelCatalog.load()) ?? []
        catalog = loadedCatalog
        recommendation = MLXModelRecommender.recommend(from: loadedCatalog, for: capabilityProvider)
        _coordinator = State(initialValue: MLXModelSelectionCoordinator(pool: pool, onValidated: onValidated))
    }

    /// Titre de la feuille, posé deux fois (barre de navigation et, sur Mac, tête du contenu).
    private static let sheetTitle = String(localized: "Modèle local", comment: "Titre de la feuille où l'on choisit le modèle d'IA qui tourne sur l'appareil (MLX). « Modèle » = modèle d'IA.")

    /// `NavigationStack` ET non une seconde feuille pour « Voir tous les modèles » : deux feuilles
    /// empilées se voyaient l'une derrière l'autre et, en fermant la seconde, on retombait sur la
    /// première sans repère (finding Q3 n°23, HIG sheets.md : « Display only one sheet at a time »).
    /// La liste complète est poussée dans la pile de cette feuille, avec son bouton retour.
    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Self.sheetTitle)
                .macSheetTitleBar(Self.sheetTitle)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // Seule sortie visible de la feuille sur iPhone et iPad : jusqu'ici, seul le geste
                    // de glissement la fermait, sans que rien ne l'indique (finding Q3 n°22). Sur Mac,
                    // la barre du bas de `EngineStatusView` porte déjà « Fermer ».
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Fermer", comment: "Bouton qui ferme un écran ou une feuille sans rien modifier : écran des clés API, feuille de choix du modèle local (Mac), visionneuse d'images, feuille ouverte. Verbe à l'infinitif.")) { dismiss() }
                            .accessibilityIdentifier("mlx.selection.close")
                    }
                }
                #endif
                .navigationDestination(isPresented: $showingFullCatalog) {
                    fullCatalogList
                }
        }
        .onChange(of: coordinator.phase) { oldValue, newValue in
            handlePhaseChange(from: oldValue, to: newValue)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                switch coordinator.phase {
                case .idle:
                    choosingContent
                case .downloading(let fractionCompleted):
                    downloadingContent(fractionCompleted: fractionCompleted)
                case .trial:
                    trialContent
                case .ready:
                    readyContent
                case .failed(let description, let isEnvironmentLimitation):
                    failedContent(description: description, isEnvironmentLimitation: isEnvironmentLimitation)
                }
            }
            .frame(maxWidth: contentMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
    }

    /// Annonce à VoiceOver la progression du téléchargement (par paliers de
    /// ~25 %) et chaque changement de phase (téléchargement → essai →
    /// prêt/échec) — sans ceci, un utilisateur VoiceOver n'a aucun signal
    /// qu'un téléchargement potentiellement long progresse, se termine, ou
    /// échoue. Reprend le pattern déjà validé par `ChatView.announce(error:)`.
    private func handlePhaseChange(
        from oldValue: MLXModelSelectionCoordinator.Phase,
        to newValue: MLXModelSelectionCoordinator.Phase
    ) {
        switch newValue {
        case .idle:
            break
        case .downloading(let fractionCompleted):
            if case .downloading = oldValue {
                // Simple progression du même téléchargement : seuls les
                // paliers ci-dessous doivent déclencher une annonce.
            } else {
                lastAnnouncedProgressMilestone = 0
            }
            let percent = Int(fractionCompleted * 100)
            let milestones = [25, 50, 75, 100]
            if let milestone = milestones.last(where: { percent >= $0 }),
               milestone != lastAnnouncedProgressMilestone {
                lastAnnouncedProgressMilestone = milestone
                AccessibilityNotification.Announcement(
                    String(localized: "Téléchargement : \(milestone) %", comment: "Annonce VoiceOver de l'avancement du téléchargement d'un modèle d'IA local ; %lld = pourcentage (25, 50, 75 ou 100).")
                ).post()
            }
        case .trial:
            AccessibilityNotification.Announcement(
                String(localized: "Téléchargement terminé. Mode essai.", comment: "Annonce VoiceOver : le modèle d'IA local est téléchargé ; l'écran passe au mode essai, où l'on pose quelques questions de démo.")
            ).post()
        case .ready:
            AccessibilityNotification.Announcement(
                String(localized: "Modèle prêt.", comment: "Annonce VoiceOver : le modèle d'IA local est validé et devient le choix par défaut.")
            ).post()
        case .failed(let description, _):
            AccessibilityNotification.Announcement(description).post()
        }
    }

    // MARK: - Choix initial

    @ViewBuilder
    private var choosingContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Choisis ton modèle local", comment: "Titre de l'écran où l'on choisit le modèle d'IA qui tourne sur l'appareil (MLX). « Modèle » = modèle d'IA.")
                .screenTitleFont()
            Text("Basé sur la puissance de ton appareil. Tu pourras en changer à tout moment.", comment: "Phrase sous le titre du choix du modèle local : les modèles proposés dépendent de la puissance de l'appareil ; « en » = du modèle.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }

        if let recommendation {
            GlassEffectContainer(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    if let fasterLessPerformant = recommendation.fasterLessPerformant {
                        modelCard(fasterLessPerformant, badge: String(localized: "Plus rapide", comment: "Pastille sur la carte du modèle d'IA local qui répond plus vite mais est moins performant que le modèle recommandé."))
                    }
                    modelCard(recommendation.recommended, badge: String(localized: "Recommandé", comment: "Pastille sur la carte du moteur d'IA ou du modèle local que l'app conseille pour cet appareil."))
                    if let morePerformantSlower = recommendation.morePerformantSlower {
                        modelCard(morePerformantSlower, badge: String(localized: "Plus performant", comment: "Pastille sur la carte du modèle d'IA local plus performant que le modèle recommandé, mais plus lent."))
                    }
                }
            }
        } else {
            Text("Aucun modèle disponible pour le moment.", comment: "Message affiché quand la liste des modèles d'IA locaux proposés pour cet appareil est vide.")
                .foregroundStyle(.secondary)
        }

        Button(String(localized: "Voir tous les modèles", comment: "Bouton qui ouvre la liste complète des modèles d'IA locaux, au-delà des trois modèles conseillés.")) {
            showingFullCatalog = true
        }
        .buttonStyle(.glass)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func modelCard(_ entry: MLXModelCatalogEntry, badge: String) -> some View {
        Button {
            coordinator.select(entry)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                CardTitleRow(title: entry.displayName, badge: badge) {
                    Text(Self.formattedSize(entry.downloadSizeBytes))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(entry.summary)
                    .font(.subheadline)
                    // Encre des légendes sur verre : `.secondary` y mesure 2,88:1 (revue R3-4).
                    .foregroundStyle(MessageBubbleView.legendStyle)
                    .multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Téléchargement

    @ViewBuilder
    private func downloadingContent(fractionCompleted: Double) -> some View {
        if let entry = coordinator.selectedEntry {
            VStack(alignment: .leading, spacing: 4) {
                Text("Téléchargement de \(entry.displayName)", comment: "Titre de l'écran pendant le téléchargement d'un modèle d'IA local ; %@ = nom du modèle.")
                    .screenTitleFont()
                Text("\(Self.formattedSize(entry.downloadSizeBytes)) • Wi-Fi requis", comment: "Sous-titre pendant le téléchargement d'un modèle d'IA local ; %@ = taille du téléchargement (par exemple « 2,1 Go »). Le téléchargement exige une connexion Wi-Fi.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: fractionCompleted)
                    .tint(.accentColor)
                Text("\(Int(fractionCompleted * 100)) %", comment: "Pourcentage d'avancement du téléchargement d'un modèle d'IA local ; %lld = nombre entre 0 et 100.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), role: .destructive) {
                coordinator.cancelDownload()
            }
            .buttonStyle(.glass)
        }
    }

    // MARK: - Mode essai

    @ViewBuilder
    private var trialContent: some View {
        if let entry = coordinator.selectedEntry {
            VStack(alignment: .leading, spacing: 4) {
                Text("Mode essai — \(entry.displayName)", comment: "Titre de l'écran où l'on essaie un modèle d'IA local avec quelques questions de démo avant de le valider ; %@ = nom du modèle.")
                    .screenTitleFont()
                Text("Pose quelques questions de démo avant de valider ce modèle par défaut.", comment: "Phrase sous le titre du mode essai : l'utilisateur teste le modèle d'IA local avant d'en faire son choix par défaut.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            GlassEffectContainer(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(coordinator.trialAnswers.enumerated()), id: \.offset) { index, answer in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(MLXModelSelectionCoordinator.trialQuestions[index])
                                .font(.subheadline.weight(.semibold))
                            Text(answer)
                                .font(.body)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    }
                }
            }

            if let nextQuestion = coordinator.nextTrialQuestion {
                Text(nextQuestion)
                    .font(.subheadline)
                Button {
                    Task { await coordinator.askNextTrialQuestion() }
                } label: {
                    if coordinator.isGeneratingTrialAnswer {
                        ProgressView()
                            .accessibilityLabel(Text("Génération de la réponse en cours", comment: "Libellé VoiceOver de l'indicateur de progression pendant que l'IA rédige la réponse, y compris celle du modèle d'IA local à une question de démo."))
                    } else {
                        Text("Poser cette question", comment: "Bouton du mode essai qui envoie au modèle d'IA local la question de démo affichée au-dessus.")
                    }
                }
                .buttonStyle(.glassProminent)
                .disabled(coordinator.isGeneratingTrialAnswer)
            }

            if coordinator.hasCompletedTrial {
                Button(String(localized: "Valider comme modèle par défaut", comment: "Bouton qui fait du modèle d'IA local essayé le modèle utilisé par défaut par l'app.")) {
                    coordinator.validateAsDefault()
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
            } else {
                // L'essai reste proposé mais jamais imposé (demande de Ben,
                // 2026-10-04) : le modèle est déjà téléchargé et fonctionnel.
                Button(String(localized: "Passer l'essai et valider", comment: "Bouton qui valide le modèle d'IA local comme modèle par défaut sans poser les questions de démo.")) {
                    coordinator.validateAsDefault()
                }
                .buttonStyle(.glass)
                .disabled(coordinator.isGeneratingTrialAnswer)
            }

            Button(String(localized: "Choisir un autre modèle", comment: "Bouton qui abandonne le modèle d'IA local en cours d'essai ou de téléchargement et revient à la liste des modèles.")) {
                coordinator.chooseAnotherModel()
            }
            .buttonStyle(.glass)
        }
    }

    // MARK: - États finaux

    @ViewBuilder
    private var readyContent: some View {
        if let entry = coordinator.selectedEntry {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(entry.displayName) est prêt", comment: "Titre affiché quand un modèle d'IA local est validé ; %@ = nom du modèle.")
                    .screenTitleFont()
                Text("Ce modèle est maintenant ton choix par défaut.", comment: "Phrase sous le titre affiché quand un modèle d'IA local vient d'être validé.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func failedContent(description: String, isEnvironmentLimitation: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // "Le téléchargement a échoué" serait factuellement faux pour une
            // limitation d'environnement (ex. Simulateur sans GPU Metal
            // complet) : rien n'a jamais été téléchargé dans ce cas.
            Text(isEnvironmentLimitation
                ? String(localized: "Indisponible dans cet environnement", comment: "Titre affiché quand le modèle d'IA local ne peut pas tourner dans l'environnement actuel (le Simulateur Xcode, sans vrai GPU) ; rien n'a été téléchargé.")
                : String(localized: "Le téléchargement a échoué", comment: "Titre affiché quand le téléchargement d'un modèle d'IA local a échoué."))
                .screenTitleFont()
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Button(String(localized: "Choisir un autre modèle", comment: "Bouton qui abandonne le modèle d'IA local en cours d'essai ou de téléchargement et revient à la liste des modèles.")) {
            coordinator.chooseAnotherModel()
        }
        .buttonStyle(.glassProminent)
    }

    // MARK: - Liste complète

    private var fullCatalogList: some View {
        List(catalog) { entry in
            Button {
                showingFullCatalog = false
                coordinator.select(entry)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 6) {
                        CardTitleRow(title: entry.displayName) {
                            Text(Self.formattedSize(entry.downloadSizeBytes))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        Text(verbatim: "\(entry.displayName), \(Self.formattedSize(entry.downloadSizeBytes)), \(entry.summary)")
                    )

                    if !entry.strengths.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(entry.strengths, id: \.self) { strength in
                                HangingLabel(strength, systemImage: "checkmark.circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text("Points forts : \(entry.strengths.joined(separator: ", "))", comment: "Libellé VoiceOver de la liste des qualités d'un modèle d'IA local ; %@ = qualités séparées par des virgules."))
                    }

                    if !entry.tradeoffs.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(entry.tradeoffs, id: \.self) { tradeoff in
                                HangingLabel(tradeoff, systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text("Compromis : \(entry.tradeoffs.joined(separator: ", "))", comment: "Libellé VoiceOver de la liste des inconvénients d'un modèle d'IA local (ce qu'il faut accepter en échange) ; %@ = inconvénients séparés par des virgules."))
                    }
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
        .navigationTitle(Text("Tous les modèles", comment: "Titre de la liste complète des modèles d'IA locaux disponibles."))
        #if os(iOS)
        // Titre en ligne : le grand titre était tronqué à AX3 (« Tous les modè… », finding Q3 n°15).
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private static func formattedSize(_ bytes: UInt64) -> String {
        ByteCountText.string(forByteCount: bytes)
    }
}

#Preview {
    MLXModelSelectionView(pool: TrivaSharedStores.preview().mlxProviderPool) { _ in }
}
