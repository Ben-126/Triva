//
//  CloudSyncEvents.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import CoreData
import Foundation

/// Un événement de synchronisation, décodé de `NSPersistentCloudKitContainer.Event` (donnée pure, testable).
nonisolated struct CloudSyncEvent: Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        case setup
        case `import`
        case export
    }

    let kind: Kind
    let startDate: Date
    /// `nil` tant que l'événement est en cours.
    let endDate: Date?
    let succeeded: Bool
    /// Détail technique pour les logs, jamais affiché tel quel.
    let errorDescription: String?

    init(kind: Kind, startDate: Date, endDate: Date?, succeeded: Bool, errorDescription: String?) {
        self.kind = kind
        self.startDate = startDate
        self.endDate = endDate
        self.succeeded = succeeded
        self.errorDescription = errorDescription
    }

    init(_ event: NSPersistentCloudKitContainer.Event) {
        let kind: Kind = switch event.type {
        case .setup: .setup
        case .import: .import
        case .export: .export
        @unknown default: .setup
        }
        self.init(
            kind: kind,
            startDate: event.startDate,
            endDate: event.endDate,
            succeeded: event.succeeded,
            errorDescription: event.error.map { String(describing: $0) }
        )
    }

    /// Décode la notification `NSPersistentCloudKitContainer.eventChangedNotification`.
    init?(notification: Notification) {
        guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
            as? NSPersistentCloudKitContainer.Event else { return nil }
        self.init(event)
    }
}

/// Ce que « Tout effacer partout » attend de la synchronisation : la confirmation que les suppressions sont parties.
@MainActor
protocol CloudExportWaiting {
    /// `true` dès qu'un export démarré APRÈS `startedAfter` s'est terminé avec succès ; `false` au bout de `timeout`.
    func waitForExport(startedAfter: Date, timeout: Duration) async -> Bool
}

/// Suit les événements du conteneur CloudKit : « Synchronisé à 14:02 », erreurs, confirmation d'export.
///
/// Écoute `NSPersistentCloudKitContainer.eventChangedNotification` sur le centre de notifications. Rien de CloudKit
/// n'est créé ici : sans synchronisation, aucune notification n'arrive et le suivi reste vide.
///
/// NON VÉRIFIÉ (jour du compte) : le lien entre SwiftData et cette notification. Repli prévu : n'afficher que l'état
/// du compte.
@MainActor
@Observable
final class CloudSyncEventMonitor: CloudExportWaiting {
    /// Instance de l'app. Créée à la première utilisation, qui est aussi celle de la fabrique d'effacement.
    static let shared = CloudSyncEventMonitor()

    private(set) var lastSuccessfulSyncDate: Date?
    private(set) var lastErrorDescription: String?
    private(set) var isSyncing = false

    /// Appelé à chaque import réussi : des données d'un autre appareil viennent d'arriver.
    var onImportSucceeded: (@MainActor () -> Void)?

    private var completedExports: [Date] = []
    private var token: (any NSObjectProtocol)?
    private let center: NotificationCenter

    init(center: NotificationCenter = .default) {
        self.center = center
        token = center.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let event = CloudSyncEvent(notification: notification) else { return }
            MainActor.assumeIsolated { self?.record(event) }
        }
    }

    isolated deinit {
        if let token { center.removeObserver(token) }
    }

    /// Enregistre un événement (appelé par la notification ; interne pour les tests).
    func record(_ event: CloudSyncEvent) {
        guard event.kind != .setup else { return }
        guard let end = event.endDate else {
            isSyncing = true
            return
        }
        isSyncing = false
        guard event.succeeded else {
            lastErrorDescription = event.errorDescription ?? "erreur inconnue"
            return
        }
        lastErrorDescription = nil
        lastSuccessfulSyncDate = end
        switch event.kind {
        case .export: completedExports.append(event.startDate)
        case .import: onImportSucceeded?()
        case .setup: break
        }
    }

    func waitForExport(startedAfter: Date, timeout: Duration) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while true {
            if completedExports.contains(where: { $0 >= startedAfter }) { return true }
            if ContinuousClock.now >= deadline || Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
