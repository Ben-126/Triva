//
//  HandoffStreamProvider.swift
//  Triva
//
//  Chantier 2.3 (mission H2) : le côté ENVOI. Quand l'autre appareil demande les flux de continuation de l'activité, le
//  système appelle le délégué de l'activité (`userActivity(_:didReceive:outputStream:)`) ; ce délégué sert la discussion.
//
//  SwiftUI possède l'`NSUserActivity` annoncée par `.userActivity(...)` et peut l'avoir prise comme délégué (pour rappeler
//  la mise à jour du contenu, `userActivityWillSave`). Le nôtre s'intercale donc comme RELAIS : il garde le délégué
//  d'origine (référence faible) et lui renvoie les rappels qu'il ne traite pas, sinon les mises à jour du brouillon de
//  H1 s'arrêteraient. NON VÉRIFIÉ sur appareil réel : si SwiftUI réinstalle son délégué, les flux ne sont jamais proposés
//  et le receveur se replie sur le texte (H1) au bout du délai.
//
//  Mission HF (01/12) : chaque étape est journalisée (`HandoffLog`), en particulier l'arrivée des flux chez l'envoyeur
//  (`userActivity(_:didReceive:outputStream:)`), l'inconnue n° 1 de l'essai réel : si ce message n'apparaît jamais dans le
//  journal de l'appareil d'origine, c'est que le système ne nous a pas rappelés (délégué remplacé, app suspendue).
//

import Foundation
import os
#if os(iOS)
import UIKit
#endif

nonisolated final class HandoffStreamProvider: NSObject, NSUserActivityDelegate, @unchecked Sendable {
    /// Donne la discussion codée pour l'identifiant ANNONCÉ par l'activité ; `nil` : rien n'est servi.
    typealias SnapshotData = @MainActor @Sendable (UUID?) -> Data?

    private let snapshotData: SnapshotData
    private let lock = NSLock()
    private weak var original: (any NSUserActivityDelegate)?

    init(snapshotData: @escaping SnapshotData) {
        self.snapshotData = snapshotData
        super.init()
    }

    // MARK: Installation

    /// Propose les flux de continuation sur cette activité, en gardant le délégué qui y était. Sans effet répété.
    func install(on activity: NSUserActivity) {
        let previous = activity.delegate
        lock.withLock {
            if let previous, previous !== self { original = previous }
        }
        activity.supportsContinuationStreams = true
        activity.delegate = self
        if previous !== self {
            let previousClass = previous.map { String(describing: type(of: $0)) } ?? "aucun"
            HandoffLog.logger.info("Envoyeur : flux proposés sur l'activité (délégué précédent : \(previousClass, privacy: .public))")
        }
    }

    /// Ne propose plus les flux et rend le délégué d'origine.
    func uninstall(from activity: NSUserActivity) {
        activity.supportsContinuationStreams = false
        let restored = lock.withLock { original }
        if activity.delegate === self { activity.delegate = restored }
    }

    // MARK: NSUserActivityDelegate

    func userActivityWillSave(_ userActivity: NSUserActivity) {
        lock.withLock { original }?.userActivityWillSave?(userActivity)
    }

    func userActivityWasContinued(_ userActivity: NSUserActivity) {
        lock.withLock { original }?.userActivityWasContinued?(userActivity)
    }

    func userActivity(_ userActivity: NSUserActivity, didReceive inputStream: InputStream, outputStream: OutputStream) {
        HandoffLog.logger.notice("Envoyeur : l'autre appareil demande la discussion, flux reçus du système")
        let pair = HandoffStreamPair(input: inputStream, output: outputStream)
        // L'identifiant lu est celui que CETTE activité a annoncé, pas celui de la fenêtre aujourd'hui.
        let advertised = (userActivity.userInfo?[HandoffPayload.Key.conversationID] as? String).flatMap { UUID(uuidString: $0) }
        guard let advertised else {
            HandoffLog.logger.error("Envoyeur : activité sans identifiant de discussion, refus")
            Self.refuse(pair)
            return
        }
        let provider = snapshotData
        Task.detached {
            let service = Task { try await HandoffStreamTransfer.serve(over: pair) { provider(advertised) } }
            // Temps d'arrière-plan épuisé : on rend la tâche tout de suite (sinon iOS arrête l'app) et on coupe le service.
            let assertion = await HandoffBackgroundAssertion.begin { service.cancel() }
            defer { Task { await assertion.end() } }
            do {
                try await service.value
            } catch {
                // Le canal a déjà fermé les flux : l'autre côté voit une fin franche.
                HandoffLog.logger.error("Envoyeur : échec du service (\(HandoffLog.describe(error), privacy: .public))")
            }
        }
    }

    /// Refus franc SANS appel bloquant : le canal ouvre les flux sur son propre fil puis les ferme ; l'autre côté voit une
    /// fin de flux, pas un silence jusqu'au délai.
    private static func refuse(_ pair: HandoffStreamPair) {
        let channel = HandoffStreamChannel(pair: pair, role: .originator)
        channel.start()
        channel.close()
    }
}

/// Sur iPhone et iPad, l'app d'origine peut passer en arrière-plan pendant qu'elle écrit : une tâche de fond lui laisse le
/// temps de finir.
nonisolated struct HandoffBackgroundAssertion: Sendable {
    #if os(iOS)
    /// Rendue une seule fois : par `end()` ou par l'expiration, le premier des deux.
    @MainActor
    private final class Token {
        var identifier: UIBackgroundTaskIdentifier = .invalid

        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
    }

    private let token: Token

    /// `onExpire` : appelé si iOS reprend le temps d'arrière-plan avant `end()` (la tâche est alors déjà rendue).
    @MainActor
    static func begin(onExpire: @escaping @Sendable () -> Void = {}) -> HandoffBackgroundAssertion {
        let token = Token()
        token.identifier = UIApplication.shared.beginBackgroundTask(withName: "Handoff") {
            MainActor.assumeIsolated {
                onExpire()
                token.end()
            }
        }
        return HandoffBackgroundAssertion(token: token)
    }

    @MainActor
    func end() { token.end() }
    #else
    @MainActor
    static func begin(onExpire: @escaping @Sendable () -> Void = {}) -> HandoffBackgroundAssertion { HandoffBackgroundAssertion() }

    @MainActor
    func end() {}
    #endif
}
