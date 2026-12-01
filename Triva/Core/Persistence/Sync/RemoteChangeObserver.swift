//
//  RemoteChangeObserver.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import CoreData
import Foundation

/// Appelle `handler` (sur le main actor) à chaque notification d'un nom donné. Sert aux changements de magasin
/// venus d'iCloud (`NSPersistentStoreRemoteChange`) : les stores incrémentent alors leur `revision`, ce qui met à
/// jour la Bibliothèque, Spotlight et le widget comme pour une écriture locale.
///
/// NON VÉRIFIÉ (jour du compte) : que SwiftData poste cette notification pour son magasin. Le contrôleur écoute
/// aussi la fin des imports CloudKit (`CloudSyncEventMonitor.onImportSucceeded`), qui couvre ce cas.
@MainActor
final class RemoteChangeObserver {
    /// `NSPersistentStoreRemoteChangeNotification` de Core Data.
    nonisolated static let storeRemoteChangeName = Notification.Name.NSPersistentStoreRemoteChange

    private var token: (any NSObjectProtocol)?
    private let center: NotificationCenter

    init(
        name: Notification.Name = RemoteChangeObserver.storeRemoteChangeName,
        center: NotificationCenter = .default,
        handler: @escaping @MainActor () -> Void
    ) {
        self.center = center
        token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }

    func stop() {
        if let token { center.removeObserver(token) }
        token = nil
    }

    isolated deinit {
        stop()
    }
}
