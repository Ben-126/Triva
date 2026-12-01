//
//  CloudSyncPreference.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation

/// Souhait de l'utilisateur : synchroniser son historique et ses favoris avec son iCloud.
///
/// **Opt-in** : éteint par défaut. Ce n'est qu'un souhait ; le mode réellement utilisé dépend aussi de
/// `CloudSyncConfiguration` et de l'état du compte (`CloudSyncMode.resolve`). Stocké dans `UserDefaults` :
/// le réglage lui-même ne se synchronise pas (décision du 2026-11-26 : pas de synchronisation des réglages en V2).
nonisolated struct CloudSyncPreference {
    static let key = "sync.icloud.enabled"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Self.key) }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }
}
