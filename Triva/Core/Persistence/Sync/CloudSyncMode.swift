//
//  CloudSyncMode.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation

/// État du compte iCloud de l'appareil, indépendant de CloudKit (traduit par `CloudKitAccountStatusProvider`).
nonisolated enum CloudAccountState: Sendable, Equatable {
    case available
    case noAccount
    case restricted
    case temporarilyUnavailable
    /// Pas encore lu, ou CloudKit n'a pas su le dire.
    case undetermined
}

/// Mode de stockage de la base : local seulement, ou synchronisée avec la base PRIVÉE iCloud de l'utilisateur.
nonisolated enum CloudSyncMode: Sendable, Hashable {
    case localOnly
    case iCloud(containerID: String)

    var isICloud: Bool {
        if case .iCloud = self { return true }
        return false
    }

    var containerID: String? {
        if case .iCloud(let id) = self { return id }
        return nil
    }

    /// Choix pur du mode. Règles : pas d'identifiant (ou vide) ⇒ local, TOUJOURS ; pas de demande de l'utilisateur ⇒
    /// local ; compte non disponible ⇒ local (on ne laisse pas CloudKit gérer une déconnexion de compte : ses
    /// données locales ne sont pas touchées tant qu'on reste en `.none`).
    static func resolve(containerID: String?, userWantsSync: Bool, account: CloudAccountState) -> CloudSyncMode {
        guard let containerID, !containerID.isEmpty, userWantsSync, account == .available else { return .localOnly }
        return .iCloud(containerID: containerID)
    }

    /// Mode d'ouverture au lancement, quand le compte n'est pas encore connu : iCloud si l'identifiant existe ET que
    /// l'utilisateur l'a demandé ; le contrôleur corrige ensuite selon l'état réel du compte.
    static func launchMode(containerID: String?, userWantsSync: Bool) -> CloudSyncMode {
        resolve(containerID: containerID, userWantsSync: userWantsSync, account: .available)
    }
}
