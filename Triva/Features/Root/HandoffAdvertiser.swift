//
//  HandoffAdvertiser.swift
//  Triva
//
//  Chantier 2.3 (missions H1 et H2) : Triva annonce au système la question en cours (Handoff), et propose la discussion
//  entière aux flux de continuation (décision de Ben, 2026-11-26). L'annonce vit dans une PETITE vue à part, posée en
//  arrière-plan de la coquille : elle lit le brouillon, qui change à chaque frappe, et la coquille entière n'a pas à être
//  réévaluée pour autant.
//
//  Mission HF (01/12) : on n'annonce que pendant que la fenêtre est au premier plan (scène `active`, `HandoffPlan.shouldAdvertise`) :
//  l'essai réel montrait l'icône encore proposée sur le Mac après avoir quitté Triva sur l'iPhone. Chaque bascule est journalisée.
//
//  Portée : la fenêtre (scène) qui porte la vue. Plusieurs fenêtres (iPad, Mac) : seule la fenêtre active est proposée
//  aux autres appareils, c'est le comportement documenté de `userActivity(_:isActive:_:)`.
//

import SwiftUI
import os

/// Ce que la fenêtre sait dire de sa question en cours.
struct HandoffAdvertiser: View {
    let session: SearchSession
    /// Cette fenêtre est-elle devant (Mac : fenêtre clé) ? Seule celle-là affiche le message de repli.
    let isForeground: @MainActor () -> Bool

    @AppStorage(SystemIntegrationPreferences.handoffKey) private var isEnabled = SystemIntegrationPreferences.handoffDefault
    @Environment(\.scenePhase) private var scenePhase
    @State private var provider: HandoffStreamProvider

    init(session: SearchSession, isForeground: @escaping @MainActor () -> Bool = { true }) {
        self.session = session
        self.isForeground = isForeground
        let history = session.stores.chatHistory
        // Réglage relu au moment de servir : éteint depuis l'annonce, rien n'est envoyé.
        _provider = State(initialValue: HandoffStreamProvider { advertisedID in
            HandoffSnapshotSource.data(
                for: advertisedID,
                isEnabled: SystemIntegrationPreferences().isHandoffEnabled,
                store: history
            )
        })
    }

    var body: some View {
        let chat = session.chatViewModel
        let payload = HandoffPlan.payload(
            isEnabled: isEnabled,
            draft: session.draft.text,
            lastQuestion: chat?.messages.last(where: { $0.role == .user })?.text,
            conversationID: chat?.currentConversationID
        )
        let isAdvertising = HandoffPlan.shouldAdvertise(hasPayload: payload != nil, isSceneActive: scenePhase == .active)
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .advertisesHandoff(isAdvertising ? payload : nil, provider: provider)
            .onChange(of: isAdvertising, initial: true) { _, advertising in
                HandoffLog.logger.notice("Annonce : \(advertising ? "active" : "arrêtée", privacy: .public) (contenu=\(payload != nil, privacy: .public), réglage=\(isEnabled, privacy: .public), scène=\(String(describing: scenePhase), privacy: .public), discussion proposée=\(payload?.conversationID != nil, privacy: .public))")
            }
            .onAppear { showPendingNotice() }
            .onChange(of: HandoffNoticeCenter.shared.revision) { showPendingNotice() }
            .onChange(of: scenePhase) { showPendingNotice() }
    }

    /// La discussion n'est pas arrivée : un message clair sous la barre de saisie de la fenêtre active (une seule le prend).
    private func showPendingNotice() {
        guard scenePhase == .active, isForeground(), let message = HandoffNoticeCenter.shared.take() else { return }
        session.ensureChatViewModel()
        session.chatViewModel?.attachmentController.reportInformation(message)
    }
}

/// Remplit l'activité annoncée avec l'état affiché. SwiftUI le rappelle à chaque enregistrement demandé par le système.
@MainActor
enum HandoffActivityFilling {
    static func fill(_ activity: NSUserActivity, payload: HandoffPayload, provider: HandoffStreamProvider) {
        activity.isEligibleForHandoff = true
        // Ni l'index de recherche, ni Siri : la question ne doit apparaître nulle part ailleurs.
        activity.isEligibleForSearch = false
        activity.isEligibleForPublicIndexing = false
        #if os(iOS)
        // N'existe pas sur macOS (erreur de compilation constatée par l'essai de la mission S23).
        activity.isEligibleForPrediction = false
        #endif
        // Aucun titre : le texte ne doit pas s'afficher ailleurs que dans l'app qui reprend la main.
        activity.title = nil
        activity.addUserInfoEntries(from: payload.userInfo)
        // SwiftUI réutilise l'activité : une clé d'un état précédent ne doit pas rester.
        if payload.conversationID == nil {
            activity.userInfo?[HandoffPayload.Key.conversationID] = nil
        }
        if payload.draftIsTyped {
            activity.userInfo?[HandoffPayload.Key.draftIsTyped] = nil
        }
        // TOUJOURS, même sans discussion : changer `supportsContinuationStreams` pendant que le système enregistre
        // l'activité fait échouer l'encodage (constaté le 31/12, iOS et macOS 27.3). L'autre appareil garde alors
        // sans doute l'ancien en-tête, sans la discussion. Sans identifiant annoncé, le relais refuse les flux.
        provider.install(on: activity)
        HandoffLog.logger.notice("Annonce : en-tête rempli (\(payload.encodedByteCount, privacy: .public) octets, discussion proposée=\(payload.conversationID != nil, privacy: .public))")
    }
}

extension View {
    /// Annonce l'activité Handoff de la fenêtre. `nil` : rien n'est annoncé (réglage éteint, rien à dire).
    ///
    /// L'en-tête ne porte jamais les réponses. L'activité propose toujours les flux de continuation (`provider`) ;
    /// l'autre appareil ne les demande que si l'en-tête annonce un identifiant de conversation.
    func advertisesHandoff(_ payload: HandoffPayload?, provider: HandoffStreamProvider) -> some View {
        userActivity(HandoffPayload.activityType, isActive: payload != nil) { activity in
            guard let payload else { return }
            HandoffActivityFilling.fill(activity, payload: payload, provider: provider)
        }
    }

    /// Reçoit l'activité Handoff d'un autre appareil. ENTRÉE EXTERNE : seule une route qui navigue ou remplit la barre de
    /// saisie en sort (`HandoffInbound`) ; rien n'est jamais envoyé.
    ///
    /// - Parameter store: l'historique local, où la discussion reçue est enregistrée (fusion ou nouvelle conversation).
    func continuesHandoff(store: ChatHistoryStore) -> some View {
        onContinueUserActivity(HandoffPayload.activityType) { activity in
            HandoffInbound.shared.receive(activity, store: store)
        }
    }
}
