//
//  VoicePreferences.swift
//  Triva
//
//  Chantier 2.7 (mission B) : le réglage « Lire les réponses aux questions dictées » (section « Voix » des Réglages,
//  faite par la mission D). ÉTEINT par défaut (choix de Ben). Dans les `UserDefaults` de l'app, jamais dans
//  l'App Group : aucune extension ne parle ni n'écoute.
//

import Foundation

nonisolated struct VoicePreferences {
    static let autoReadKey = "voice.autoRead.enabled"
    static let autoReadDefault = false

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Lire toute seule la réponse à une question DICTÉE (jamais à une question tapée).
    var isAutoReadEnabled: Bool {
        get { defaults.object(forKey: Self.autoReadKey) as? Bool ?? Self.autoReadDefault }
        nonmutating set { defaults.set(newValue, forKey: Self.autoReadKey) }
    }
}
