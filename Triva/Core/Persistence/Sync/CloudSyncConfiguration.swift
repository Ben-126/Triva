//
//  CloudSyncConfiguration.swift
//  Triva
//
//  Chantier 2.3 (mission K2) : synchronisation iCloud privée « prête à brancher ».
//

import Foundation

/// Interrupteur de code UNIQUE de la synchronisation iCloud.
///
/// Tant que `containerIdentifier` vaut `nil` (compte Apple gratuit : ni iCloud ni notifications push, voir
/// `S0bis-capacites`), tout le code de synchronisation reste inerte :
/// - aucun `CKContainer` n'est JAMAIS créé (le créer sans l'entitlement iCloud fait **planter** l'app, ce n'est pas
///   une erreur rattrapable) ;
/// - la base s'ouvre avec `cloudKitDatabase: .none` ;
/// - la section « iCloud » des Réglages reste cachée (mission K3).
///
/// Le jour du compte payant : capacité iCloud (CloudKit) et Push dans Xcode, puis cette seule ligne devient
/// `"iCloud.com.benpodrojsky.Triva"` (liste complète : spec 2.3 §7).
nonisolated enum CloudSyncConfiguration {
    /// Identifiant du conteneur CloudKit, `nil` tant que l'app n'a pas le droit d'en utiliser un.
    static let containerIdentifier: String? = nil

    /// Une synchronisation est-elle possible dans ce build ?
    static var isAvailable: Bool { containerIdentifier?.isEmpty == false }

    /// Délai maximal d'attente de l'envoi des suppressions à iCloud pendant « Tout effacer partout ».
    static let exportTimeout: Duration = .seconds(30)
}
