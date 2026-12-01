//
//  FavoritesDeduplicator.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation

/// Détecte les favoris en double d'un même message.
///
/// CloudKit n'impose aucune unicité : deux appareils qui mettent le même message en favori hors ligne créent deux
/// `StoredFavorite` de même `messageID`. On garde le plus ancien (`savedAt`), les autres sont à supprimer. À égalité
/// de date, l'identifiant départage : le même ensemble donne toujours le même survivant, sur tous les appareils.
nonisolated enum FavoritesDeduplicator {
    struct Entry: Sendable, Equatable {
        let id: UUID
        let messageID: UUID
        let savedAt: Date
    }

    /// Identifiants (`Entry.id`) des favoris à supprimer.
    static func duplicates(in entries: [Entry]) -> [UUID] {
        var survivors: [UUID: Entry] = [:]
        var removed: [UUID] = []
        for entry in entries {
            guard let current = survivors[entry.messageID] else {
                survivors[entry.messageID] = entry
                continue
            }
            if isPreferred(entry, over: current) {
                removed.append(current.id)
                survivors[entry.messageID] = entry
            } else {
                removed.append(entry.id)
            }
        }
        return removed
    }

    private static func isPreferred(_ candidate: Entry, over current: Entry) -> Bool {
        if candidate.savedAt != current.savedAt { return candidate.savedAt < current.savedAt }
        return candidate.id.uuidString < current.id.uuidString
    }
}
