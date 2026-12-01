//
//  CloudKitAccountStatusProvider.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import CloudKit
import Foundation

/// Fournisseur réel d'état de compte. **Aucun code d'app ne l'instancie sans identifiant de conteneur** (voir
/// `CloudAccountStatusProviders.make`). Le `CKContainer` n'est créé qu'au premier `status()`, jamais à l'`init`.
nonisolated struct CloudKitAccountStatusProvider: CloudAccountStatusProviding {
    let containerIdentifier: String

    var changeNotificationName: Notification.Name { .CKAccountChanged }

    func status() async -> CloudAccountState {
        do {
            let status = try await CKContainer(identifier: containerIdentifier).accountStatus()
            return Self.state(for: status)
        } catch {
            return .undetermined
        }
    }

    /// Traduction pure, testée sans CloudKit réel.
    static func state(for status: CKAccountStatus) -> CloudAccountState {
        switch status {
        case .available: .available
        case .noAccount: .noAccount
        case .restricted: .restricted
        case .temporarilyUnavailable: .temporarilyUnavailable
        case .couldNotDetermine: .undetermined
        @unknown default: .undetermined
        }
    }
}
