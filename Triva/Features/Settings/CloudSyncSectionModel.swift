//
//  CloudSyncSectionModel.swift
//  Triva
//
//  Chantier 2.3 (mission K3) : état de la section « iCloud » des Réglages.
//
//  Le souhait de l'utilisateur vit dans `UserDefaults` (`CloudSyncPreference`), qui n'est pas observable : le modèle
//  le recopie dans `isEnabled` pour que le réglage se redessine. Le contrôleur passe par un protocole pour que les
//  tests n'aient ni CloudKit ni base.
//

import Foundation
import Observation

/// Ce que la section demande à la synchronisation. `CloudSyncController` s'y conforme.
@MainActor
protocol CloudSyncControlling: AnyObject {
    var userWantsSync: Bool { get }
    var accountState: CloudAccountState { get }
    func setSyncEnabled(_ enabled: Bool) async throws(CloudSyncController.ChangeError)
}

extension CloudSyncController: CloudSyncControlling {}

@MainActor
@Observable
final class CloudSyncSectionModel {
    private(set) var isEnabled: Bool
    private(set) var isChanging = false
    /// Message du dernier changement raté, effacé à la tentative suivante.
    private(set) var failureMessage: String?

    private let controller: any CloudSyncControlling
    private let monitor: CloudSyncEventMonitor

    init(controller: any CloudSyncControlling, monitor: CloudSyncEventMonitor) {
        self.controller = controller
        self.monitor = monitor
        isEnabled = controller.userWantsSync
    }

    /// Allume ou éteint. Éteindre ne supprime rien : la copie iCloud reste (décision de Ben, 2026-11-26).
    func setEnabled(_ enabled: Bool) async {
        guard !isChanging else { return }
        isChanging = true
        failureMessage = nil
        do {
            try await controller.setSyncEnabled(enabled)
        } catch {
            failureMessage = CloudSyncSectionPresentation.message(for: error)
        }
        isEnabled = controller.userWantsSync
        isChanging = false
    }

    /// Ligne d'état sous le réglage (compte, synchronisation en cours, dernière synchronisation).
    var statusText: String? {
        CloudSyncSectionPresentation.statusText(
            isEnabled: isEnabled,
            account: controller.accountState,
            isSyncing: monitor.isSyncing,
            lastSuccessfulSync: monitor.lastSuccessfulSyncDate,
            hasError: monitor.lastErrorDescription != nil
        )
    }

    /// Pied de section : l'échec d'un changement d'abord, sinon la ligne d'état.
    var footerText: String? { failureMessage ?? statusText }
}
