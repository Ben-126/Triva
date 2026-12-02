//
//  ChatComposerView.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import SwiftUI

// MARK: - Présentation (logique pure, testable)

/// Règles de la barre de saisie, isolées de la vue pour être testées sans interface.
nonisolated enum ChatComposerPresentation {

    /// Nombre de lignes du champ aux tailles d'accessibilité : assez pour relire une question
    /// longue à AX3 sans que la barre ne mange le fil (au-delà, le champ défile).
    static let accessibilityLineLimit = 1...4

    /// Le champ passe-t-il seul sur sa propre ligne, boutons en dessous ?
    ///
    /// Oui aux tailles d'accessibilité (AX1 à AX5) : entre trombone, mode et envoi agrandis,
    /// le champ tombait à environ 85 pt utiles sur un iPhone de 402 pt, et le placeholder
    /// « Pose ta qu… » rapetissait alors que tout le reste grossissait (QA Q3, finding 3).
    /// Taille de texte et non largeur d'écran : c'est le texte qui grossit, pas l'écran
    /// qui rétrécit.
    ///
    /// Sauf quand la HAUTEUR est compacte (iPhone en paysage) : la largeur ne manque plus
    /// (≈ 870 pt), c'est la hauteur, et deux rangées plus le clavier ne laissaient au champ que
    /// 5 pt, bouton d'envoi caché sous le clavier (constaté à AX3 en paysage, test03).
    static func stacksField(isAccessibilitySize: Bool, isVerticallyCompact: Bool = false) -> Bool {
        isAccessibilitySize && !isVerticallyCompact
    }

    /// Le texte qu'un Retour vient d'envoyer, s'il y en a un.
    ///
    /// Aux tailles d'accessibilité, le champ est multiligne (`axis: .vertical`), et un champ
    /// multiligne insère un saut de ligne au lieu d'appeler `onSubmit`. Pour garder « Retour
    /// envoie » partout, on reconnaît la frappe d'un Retour : le nouveau texte est l'ancien
    /// plus un seul `\n` en fin. Un collage de plusieurs lignes ne ressemble pas à ça, il
    /// n'envoie donc rien. Renvoie le texte sans ce saut de ligne, ou `nil`.
    static func submittedText(old: String, new: String) -> String? {
        guard new.count == old.count + 1, new.hasSuffix("\n"), new.dropLast() == old[...] else {
            return nil
        }
        return old
    }
}

// MARK: - Moteur IA dans la barre

/// Badge moteur (icône seule) et « Changer de moteur », posés en tête de la barre de saisie quand
/// la hauteur ne laisse plus de place à une rangée d'en-tête (`EngineHeaderLayout.badgeIsIconOnly` :
/// iPhone en paysage, AX3 et plus, clavier ouvert). La largeur, elle, ne manque pas. Le badge
/// garde son libellé d'accessibilité complet et ses identifiants, le bouton aussi.
struct ComposerEngineAccessory {
    let icon: String
    let text: String
    let onChangeEngine: () -> Void
}

// MARK: - Vue

/// Barre de saisie du chat : fichiers joints au-dessus (`FileAttachmentTray`, frère du
/// conteneur : il ouvre le sien), puis trombone, mode de réponse, champ, envoi.
///
/// Sortie de `ChatView.swift` (mission C1), qui frôlait la limite de 800 lignes.
/// L'état (brouillon, `Task` d'envoi, focus) reste dans `ChatView` : il sert aussi au fil
/// (suggestions, relance, toucher qui ferme le clavier). Cette vue ne fait que l'afficher.
///
/// Trombone et mode en `.glass` (actions secondaires), envoi seul en `.glassProminent`
/// (DESIGN.md). Un seul `GlassEffectContainer` pour ces frères de verre. Le champ porte le
/// verre INTERACTIF que prescrit DESIGN.md (« Barre de recherche ») : le choix du mode est un
/// popover présenté hors de cette hiérarchie, il ne se fait plus voler ses touchers (voir
/// `ResponseModeSelector`). Décision de Ben, 2026-11-11.
struct ChatComposerView: View {
    let attachmentController: FileAttachmentController
    let responseModeStore: ResponseModeSettingsStore
    @Binding var draft: String
    var isDraftFocused: FocusState<Bool>.Binding
    let isGenerating: Bool
    let isSendDisabled: Bool
    let contentMaxWidth: CGFloat?
    let onSend: () -> Void
    let onStop: () -> Void
    /// Non `nil` : la rangée moteur de l'en-tête vit ici (voir `ComposerEngineAccessory`).
    var engineAccessory: ComposerEngineAccessory?
    /// Montre « Fermer le clavier » dans la barre de saisie (voir `ComposerKeyboardLayout`) : iPhone Duo plié,
    /// où la barre d'onglets et le fil ne laissent aucun autre moyen de le fermer sans envoyer. Dans la barre
    /// et pas en `ToolbarItem(placement: .keyboard)` : sur iOS 27 le système pose cet élément en pastille
    /// flottante sur le bord du clavier, qui recouvrait le bouton d'envoi (constaté sur le Duo plié).
    var showsKeyboardDismissButton = false
    /// Dictée (chantier 2.7) : `nil` dans les aperçus. Tant que `voiceEnabled` est faux, rien ne change à l'écran.
    var dictation: DictationController?
    var voiceEnabled = TrivaFeatureFlags.voiceInput

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    private var dictationState: DictationState { dictation?.state ?? .idle }
    private var voiceIsAvailable: Bool { voiceEnabled && dictation != nil }

    private var primaryAction: ComposerPrimaryAction {
        ComposerPrimaryAction.resolve(
            draftIsEmpty: draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            isGenerating: isGenerating,
            isDictating: dictationState.isActive,
            voiceEnabled: voiceIsAvailable
        )
    }

    private var stacksField: Bool {
        #if os(iOS)
        let isVerticallyCompact = verticalSizeClass == .compact
        #else
        let isVerticallyCompact = false
        #endif
        return ChatComposerPresentation.stacksField(
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
            isVerticallyCompact: isVerticallyCompact
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if !attachmentController.isEmpty {
                FileAttachmentTray(controller: attachmentController)
                    .frame(maxWidth: contentMaxWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            }

            GlassEffectContainer(spacing: 12) {
                bar
                    .frame(maxWidth: contentMaxWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }

            if voiceIsAvailable, DictationPresentation.statusContent(for: dictationState) != nil {
                DictationStatusLine(state: dictationState)
                    .frame(maxWidth: contentMaxWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private var bar: some View {
        if stacksField {
            VStack(spacing: 12) {
                // Portrait AX3 clavier ouvert (mission AX3) : la rangée moteur a quitté l'en-tête,
                // elle prend ici sa propre ligne, faute de largeur à côté des boutons du bas.
                if engineAccessory != nil {
                    HStack(spacing: 12) {
                        engineControls
                        Spacer(minLength: 0)
                    }
                }
                field
                HStack(spacing: 12) {
                    secondaryActions
                    Spacer(minLength: 0)
                    dismissKeyboardButton
                    primaryButton
                }
            }
        } else {
            HStack(spacing: 12) {
                engineControls
                secondaryActions
                field
                dismissKeyboardButton
                primaryButton
            }
        }
    }

    /// Ferme le clavier SANS envoyer : le brouillon reste dans la barre de saisie.
    @ViewBuilder
    private var dismissKeyboardButton: some View {
        if showsKeyboardDismissButton, isDraftFocused.wrappedValue {
            Button(String(localized: "Fermer le clavier", comment: "Libellé VoiceOver du bouton qui ferme le clavier sans envoyer le brouillon."), systemImage: "keyboard.chevron.compact.down") {
                isDraftFocused.wrappedValue = false
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .accessibilityIdentifier("chat.dismissKeyboard")
        }
    }

    @ViewBuilder
    private var engineControls: some View {
        if let engineAccessory {
            EngineBadge(
                badge: (engineAccessory.icon, engineAccessory.text, ""),
                showsCaption: false,
                badgeIdentifier: "search.engineBadge",
                iconOnly: true
            )
            Button(String(localized: "Changer de moteur", comment: "Change de moteur d'IA (Apple Intelligence, modèle local ou clé API) en cours de conversation. Trois usages : info-bulle et libellé VoiceOver du bouton, titre de l'écran de choix, titre de la feuille de choix. « Moteur » = moteur d'IA."), systemImage: "arrow.triangle.2.circlepath", action: engineAccessory.onChangeEngine)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .accessibilityIdentifier("search.changeEngine")
        }
    }

    /// Le contrôleur du ViewModel, jamais un `@State` d'ici : ses fichiers n'atteindraient pas
    /// le pipeline.
    @ViewBuilder
    private var secondaryActions: some View {
        FileAttachmentPicker(controller: attachmentController, draft: $draft)
        ResponseModeSelector(store: responseModeStore)
    }

    /// `.textFieldStyle(.plain)` : sur Mac, le style par défaut dessinait un champ arrondi
    /// système à l'intérieur de la forme de verre, un double contour (QA Q3, finding 24).
    /// Sans effet visible sur iOS.
    @ViewBuilder
    private var field: some View {
        Group {
            if stacksField {
                TextField(placeholder, text: $draft, axis: .vertical)
                    .lineLimit(ChatComposerPresentation.accessibilityLineLimit)
                    .onChange(of: draft) { oldValue, newValue in
                        guard let submitted = ChatComposerPresentation.submittedText(old: oldValue, new: newValue) else { return }
                        draft = submitted
                        // Un champ d'une ligne rend le focus quand on valide avec Retour, et le
                        // clavier se range. Le champ multiligne ne le fait pas : sans cette ligne,
                        // le clavier restait ouvert après chaque envoi à AX3 et cachait la barre
                        // d'onglets (constaté sur iPhone 18 Pro, test03).
                        isDraftFocused.wrappedValue = false
                        onSend()
                    }
            } else {
                TextField(placeholder, text: $draft)
            }
        }
        .textFieldStyle(.plain)
        .focused(isDraftFocused)
        .acceptsComposerPaste(controller: attachmentController, isFieldFocused: { isDraftFocused.wrappedValue })
        .onSubmit(onSend)
        .accessibilityIdentifier("chat.input")
        .overlay(alignment: .trailing) { listeningWaveform }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
    }

    private var placeholder: String {
        voiceIsAvailable ? DictationPresentation.placeholder(for: dictationState) : DictationPresentation.idlePlaceholder
    }

    /// Vague animée pendant l'écoute (spec §4.1) : symbole seul, couleur d'accent pleine, sans halo. Sans mouvement quand
    /// « Réduire les animations » est actif. Ignorée par VoiceOver : le bouton annonce déjà « J'écoute ».
    @ViewBuilder
    private var listeningWaveform: some View {
        if voiceIsAvailable, DictationPresentation.showsWaveform(for: dictationState) {
            Image(systemName: "waveform")
                .foregroundStyle(.tint)
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    /// Envoyer, Arrêter la génération, Dicter ou Arrêter la dictée (`ComposerPrimaryAction`).
    private var primaryButton: some View {
        let action = primaryAction
        return Button {
            perform(action)
        } label: {
            Image(systemName: action.symbolName)
        }
        .buttonStyle(.glassProminent)
        .disabled(action == .send && isSendDisabled)
        .accessibilityLabel(action.accessibilityLabel)
        .accessibilityValue(voiceIsAvailable ? DictationPresentation.accessibilityValue(for: dictationState) : "")
        .accessibilityIdentifier(action.accessibilityIdentifier)
        // Échap arrête la génération (clavier matériel, Mac et iPad) ; rien le reste du temps,
        // pour ne jamais envoyer par accident.
        .keyboardShortcut(action == .stop ? KeyboardShortcut.cancelAction : nil)
        .background { dictationShortcut }
    }

    private func perform(_ action: ComposerPrimaryAction) {
        switch action {
        // Affordance d'annulation : sans elle, une génération qui ne répond plus (ex.
        // connexion BYOK qui pend) tourne jusqu'au timeout réseau par défaut.
        case .stop: onStop()
        case .send: onSend()
        case .dictate: dictation?.start()
        case .stopDictation: dictation?.stop()
        }
    }

    /// ⇧⌘D « Dicter la question » (Mac et iPad), même quand le bouton principal est « Envoyer » parce que le brouillon a du
    /// texte. Bouton invisible, hors de l'arbre d'accessibilité : le vrai bouton garde ses libellés. Jamais sur « Envoyer ».
    @ViewBuilder
    private var dictationShortcut: some View {
        if voiceIsAvailable, !isGenerating {
            Button(String(localized: "Dicter la question", comment: "Démarre ou arrête la dictée vocale de la question dans la barre de saisie. Deux usages : commande de menu (Mac, iPad avec clavier, Maj-Commande-D) et libellé VoiceOver du bouton principal de la barre de saisie quand le champ est vide.")) {
                if dictationState.isActive { dictation?.stop() } else { dictation?.start() }
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Previews

private struct ChatComposerPreviewHost: View {
    @State private var draft = ""
    @FocusState private var focused: Bool
    private let controller = FileAttachmentController(store: AttachmentStore())

    var body: some View {
        VStack {
            Spacer()
            ChatComposerView(
                attachmentController: controller,
                responseModeStore: ResponseModeSettingsStore(),
                draft: $draft,
                isDraftFocused: $focused,
                isGenerating: false,
                isSendDisabled: draft.isEmpty,
                contentMaxWidth: nil,
                onSend: {},
                onStop: {}
            )
        }
    }
}

#Preview("Barre de saisie") {
    ChatComposerPreviewHost()
}

#Preview("Barre de saisie — AX3") {
    ChatComposerPreviewHost()
        .dynamicTypeSize(.accessibility3)
}
