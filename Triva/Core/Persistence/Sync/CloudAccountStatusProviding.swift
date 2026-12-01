//
//  CloudAccountStatusProviding.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation

/// Dit si un compte iCloud est utilisable sur cet appareil. Les tests n'utilisent que des faux.
nonisolated protocol CloudAccountStatusProviding: Sendable {
    func status() async -> CloudAccountState

    /// Notification qui annonce un changement de compte (`CKAccountChanged` pour le vrai fournisseur) : on relit
    /// alors `status()`.
    var changeNotificationName: Notification.Name { get }
}

/// Fabrique du fournisseur réel. **Seul endroit** qui peut mener à un `CKContainer`, et seulement avec un
/// identifiant non vide : sans identifiant, elle rend `nil` et rien de CloudKit n'est touché.
nonisolated enum CloudAccountStatusProviders {
    static func make(containerIdentifier: String?) -> (any CloudAccountStatusProviding)? {
        guard let containerIdentifier, !containerIdentifier.isEmpty else { return nil }
        return CloudKitAccountStatusProvider(containerIdentifier: containerIdentifier)
    }
}
