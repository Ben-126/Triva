//
//  AIEngineSelectionView.swift
//  Triva
//
//  Created by ben podrojsky on 27/08/2026.
//

import SwiftUI

/// Écran de choix du moteur IA (0.3) : 3 cartes (Apple Intelligence / MLX local /
/// clé API perso), avec présélection automatique de l'option recommandée pour
/// l'appareil détecté — le choix reste libre. Réutilisable depuis l'onboarding
/// initial ou depuis les Réglages (1.15) pour changer de moteur à tout moment.
struct AIEngineSelectionView: View {
    @State private var selection: AIEngineOption
    private let recommendation: AIEngineRecommendation
    private let onConfirm: (AIEngineOption) -> Void
    /// `nil` à la première ouverture (aucun moteur encore choisi : il n'y a rien
    /// vers quoi revenir) ; fourni quand on CHANGE de moteur, pour pouvoir
    /// renoncer sans devoir reconfirmer un moteur (demande de Ben, 2026-10-08).
    /// Les Réglages ne le passent pas : leur feuille a déjà son propre « Annuler ».
    private let onCancel: (() -> Void)?
    /// Cloud privé d'Apple ou appareil (mission A4). Le choix n'est montré que si le cloud est
    /// proposé, et n'est ÉCRIT qu'à « Continuer » : « Annuler » ne change rien (vérifié par Q1).
    private let appleModel: AppleIntelligenceModelCoordinator
    @State private var appleModelChoice: AppleIntelligenceModelKind

    /// `true` au premier lancement (aucun moteur encore choisi) : logo, titre d'accroche et phrase
    /// d'accueil. En changement de moteur, ce texte n'a pas de sens — on y est déjà, depuis les
    /// Réglages, et il n'y a pas de « suite » (finding Q3 n°18, HIG writing.md : « Match your tone
    /// to the context »). Le titre est alors porté par la barre de navigation de l'appelant.
    private let isFirstLaunch: Bool
    /// Hauteur visible de la zone de défilement, pour centrer le contenu sur un grand écran (iPad).
    @State private var viewportHeight: CGFloat = 0
    /// Hauteur du contenu sans les boutons, et des boutons seuls : voir `OnboardingActionPlacement`
    /// (iPhone Duo plié : « Continuer » tombait sous le bord bas, mission I1).
    @State private var contentHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0

    private var actionsArePinned: Bool {
        OnboardingActionPlacement.isPinned(
            contentHeight: contentHeight,
            actionsHeight: actionsHeight + OnboardingActionPlacement.actionsLeadingSpacing + OnboardingActionPlacement.bottomPadding,
            viewportHeight: viewportHeight
        )
    }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Largeur de contenu plafonnée en `regular` (iPad/Mac) — même principe
    /// que `ChatView.contentMaxWidth`, pour éviter que les cartes et le
    /// bouton "Continuer" ne s'étirent bord à bord sur un grand écran.
    private var contentMaxWidth: CGFloat? {
        horizontalSizeClass == .regular ? 640 : nil
    }

    init(
        capabilityProvider: any DeviceCapabilityProviding = SystemDeviceCapabilityProvider(),
        currentSelection: AIEngineOption? = nil,
        onCancel: (() -> Void)? = nil,
        appleModel: AppleIntelligenceModelCoordinator = .shared,
        onConfirm: @escaping (AIEngineOption) -> Void
    ) {
        let recommendation = AIProviderSelector.recommend(for: capabilityProvider)
        self.recommendation = recommendation
        _selection = State(initialValue: currentSelection ?? recommendation.option)
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.isFirstLaunch = currentSelection == nil
        self.appleModel = appleModel
        _appleModelChoice = State(initialValue: appleModel.effectivePreference)
    }

    /// Le sélecteur cloud privé / appareil n'existe que si le cloud est proposé.
    private var showsAppleModelChoice: Bool {
        selection == .appleIntelligence && appleModel.isPrivateCloudOffered
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 32) {
                    if isFirstLaunch {
                        header
                    }
                    engineCards
                }
                .padding(.top, OnboardingActionPlacement.contentTopPadding)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }

                if !actionsArePinned {
                    actions
                        .padding(.top, OnboardingActionPlacement.actionsLeadingSpacing)
                }
            }
            .frame(maxWidth: contentMaxWidth)
            .padding(.horizontal, 20)
            .padding(.bottom, OnboardingActionPlacement.bottomPadding)
            // Sur grand écran, le contenu est centré dans la hauteur visible : calé en haut, il
            // laissait ≈ 60 % de l'iPad vide et se lisait comme un écran d'iPhone posé là
            // (finding Q3 n°52). Sur iPhone la hauteur du contenu dépasse déjà la zone visible.
            .frame(maxWidth: .infinity, minHeight: horizontalSizeClass == .regular ? viewportHeight : nil)
        }
        // Le texte qui défile sous les boutons épinglés s'estompe au lieu de les traverser (Duo plié, mission I1).
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        // Les boutons restent visibles quand le contenu déborde (iPhone Duo plié, mission I1).
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if actionsArePinned {
                actions
                    .frame(maxWidth: contentMaxWidth)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
            }
        }
        // Mesurée APRÈS la barre du bas : la zone de défilement rétrécit quand la barre apparaît (constaté sur
        // l'iPhone 18 Pro, où les boutons restaient épinglés à tort), alors que ce cadre extérieur garde la même
        // hauteur, barre ou non. Aucune oscillation possible.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .task {
            appleModel.refreshStatus()
        }
    }

    private var engineCards: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                engineCard(
                    option: .appleIntelligence,
                    title: "Apple Intelligence",
                    subtitle: appleModel.isPrivateCloudOffered
                        ? AppleIntelligenceModelCopy.engineCardSubtitle
                        : String(localized: "Gratuit, sur l'appareil. Nécessite un appareil compatible avec Apple Intelligence activé.", comment: "Description de la carte « Apple Intelligence » dans le choix du moteur d'IA : gratuit, tourne sur l'appareil, demande un appareil compatible. « Apple Intelligence » est un nom propre.")
                )
                if showsAppleModelChoice {
                    AppleIntelligenceModelSegmentedChoice(selection: $appleModelChoice)
                }
                engineCard(
                    option: .mlxLocal,
                    title: String(localized: "Modèle local (MLX)", comment: "Nom de la carte du moteur d'IA qui tourne sur l'appareil dans le choix du moteur. MLX est un nom technique, il ne se traduit pas."),
                    subtitle: String(localized: "Gratuit, sur l'appareil. Un modèle adapté à la puissance de ton appareil te sera proposé au choix.", comment: "Description de la carte « Modèle local (MLX) » dans le choix du moteur d'IA : gratuit, tourne sur l'appareil ; l'app propose ensuite un modèle selon la puissance de l'appareil.")
                )
                engineCard(
                    option: .cloudBYOK,
                    title: String(localized: "Clé API personnelle", comment: "Nom d'un moteur d'IA en ligne : celui qui utilise la clé API personnelle de l'utilisateur chez un fournisseur. Sert de nom de carte dans le choix du moteur, de titre de section des Réglages et de titre du badge de confidentialité du moteur. « Clé » = clé API."),
                    subtitle: Self.cloudKeyCardSubtitle
                )
                // Mention validée par Ben : payant chez le fournisseur, gratuit chez Triva.
                PaidKeyNoticeText()
                    .padding(.horizontal, 4)
            }
        }
    }

    /// « Continuer » (ou « Utiliser ce moteur ») et « Annuler ». Mesurée à part : voir `OnboardingActionPlacement`.
    private var actions: some View {
        VStack(spacing: 32) {
            Button(isFirstLaunch
                ? String(localized: "Continuer", comment: "Bouton qui valide le moteur d'IA choisi au premier lancement et passe à l'étape suivante.")
                : String(localized: "Utiliser ce moteur", comment: "Bouton qui valide le nouveau moteur d'IA choisi, quand on change de moteur depuis les Réglages. « Moteur » = moteur d'IA.")) {
                if showsAppleModelChoice {
                    appleModel.preference = appleModelChoice
                }
                onConfirm(selection)
            }
            .buttonStyle(.glassProminent)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("engine.continue")

            if let onCancel {
                Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), action: onCancel)
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("engine.cancel")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
    }

    /// Texte de la carte « Clé API personnelle » (finding Q3 n°2). L'ancienne phrase, « ta clé reste
    /// uniquement sur cet appareil », était fausse dans le sens rassurant : la clé part à chaque
    /// requête chez le fournisseur, avec les questions, et rien ne le disait au moment du choix.
    /// Ce texte dit les deux : où vont les questions, et où reste la clé. Il n'y a aucun serveur de
    /// Triva entre les deux. Le coût est dit par la mention `PaidKeyNotice` affichée juste dessous
    /// (doublon « Payant » retiré, décision de Ben du 2026-11-18, Q-C5).
    static let cloudKeyCardSubtitle = String(
        localized: "Le plus puissant. Tes questions lui sont envoyées directement\u{00A0}; ta clé reste dans le Trousseau de cet appareil.",
        comment: "Description de la carte « Clé API personnelle » dans le choix du moteur d'IA : les questions partent directement chez le fournisseur choisi, la clé reste dans le Trousseau (Keychain) de l'appareil. L'espace avant « ; » est insécable (typographie française) : à retirer dans les autres langues."
    )

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image("TrivaLockup")
                .resizable()
                .scaledToFit()
                .frame(height: 32)
                // Sans libellé, VoiceOver lirait le nom de l'image (« TrivaLockup ») sur le tout premier écran.
                .accessibilityLabel(Text(verbatim: "Triva"))

            VStack(alignment: .leading, spacing: 4) {
                Text("Choisis ton moteur IA", comment: "Titre de l'écran d'accueil où l'on choisit le moteur d'IA (Apple Intelligence, modèle local ou clé API). « Moteur » = moteur d'IA.")
                    .screenTitleFont()
                Text("Tu pourras en changer à tout moment depuis les Réglages.", comment: "Phrase sous le titre du choix du moteur d'IA ; « en » = du moteur ; « Réglages » = les Réglages de Triva (pas l'app Réglages du système).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func engineCard(option: AIEngineOption, title: String, subtitle: String) -> some View {
        let isSelected = selection == option
        let isRecommended = recommendation.option == option

        Button {
            selection = option
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                CardTitleRow(title: title, badge: isRecommended ? String(localized: "Recommandé", comment: "Pastille sur la carte du moteur d'IA ou du modèle local que l'app conseille pour cet appareil.") : nil) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        .accessibilityHidden(true)
                }
                Text(subtitle)
                    .font(.subheadline)
                    // Encre des légendes sur verre (DESIGN.md) : `.secondary` y mesure 2,88:1, et ce
                    // sous-titre porte la promesse de confidentialité (revue R3-4).
                    .foregroundStyle(MessageBubbleView.legendStyle)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(
                isSelected ? .regular.tint(.accentColor.opacity(0.12)).interactive() : .regular.interactive(),
                in: .rect(cornerRadius: 20)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("engine.card.\(option.rawValue)")
    }
}

#Preview("Premier lancement") {
    AIEngineSelectionView { _ in }
}

#Preview("Changement de moteur") {
    AIEngineSelectionView(currentSelection: .cloudBYOK, onCancel: {}) { _ in }
}

#Preview("Cloud privé d'Apple proposé") {
    AIEngineSelectionView(
        currentSelection: .appleIntelligence,
        appleModel: AppleIntelligenceModelCoordinator(
            probe: FixedPrivateCloudProbe(status: .available),
            preferenceStore: AppleIntelligenceModelPreference(userDefaults: UserDefaults(suiteName: "preview.appleModel") ?? .standard)
        )
    ) { _ in }
}
