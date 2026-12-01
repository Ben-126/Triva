//
//  FavoritesStore+Deduplication.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation
import SwiftData

extension FavoritesStore: DuplicateRemoving {
    /// Retire les favoris en double d'un même message, venus d'iCloud (CloudKit n'impose aucune unicité) : on garde le
    /// plus ancien (`FavoritesDeduplicator`). Ne fait aucune écriture, donc ne change pas `revision`, s'il n'y en a pas.
    @discardableResult
    func removeDuplicates() throws -> Int {
        let context = try readyContext()
        let all = try favorites()
        let entries = all.map { FavoritesDeduplicator.Entry(id: $0.id, messageID: $0.messageID, savedAt: $0.savedAt) }
        let doomed = Set(FavoritesDeduplicator.duplicates(in: entries))
        guard !doomed.isEmpty else { return 0 }
        let victims = all.filter { doomed.contains($0.id) }
        for favorite in victims {
            context.delete(favorite)
        }
        try save(operation: "retrait des favoris en double")
        return victims.count
    }
}
