//
//  TrustedSites.swift
//  Triva
//
//  Lot cyber C7 (décision de Ben, 2026-12-25).
//

import Foundation
import OSLog
import SwiftData

/// Site que l'utilisateur a accepté d'ouvrir depuis une réponse : son hôte EXACT, et rien d'autre (ni date, ni
/// adresse). Modèle SwiftData, dans la même base que l'historique, pour passer d'un appareil à l'autre avec la même
/// synchronisation iCloud (éteinte : `CloudSyncConfiguration`) et partir avec le même « Tout effacer ».
///
/// Règles CloudKit : valeur par défaut, pas de contrainte d'unicité. Un doublon venu d'un autre appareil est sans effet.
@Model
nonisolated final class StoredTrustedSite {
    /// Hôte normalisé (`URL.normalizedHost`), jamais l'hôte affiché.
    var host: String = ""

    init(host: String) {
        self.host = host
    }
}

/// Mémoire des sites autorisés, derrière un protocole pour les tests.
@MainActor
protocol TrustedSiteRemembering: AnyObject {
    var trustedHosts: Set<String> { get }
    func trust(_ host: String)
}

/// Sites autorisés de l'app, sur le stockage partagé avec l'historique et les favoris.
///
/// Rien n'est gardé en mémoire : la base est relue à chaque lien touché, donc un site arrivé d'un autre appareil compte
/// tout de suite, et « Tout effacer » (qui change de conteneur) aussi. Au moindre doute (base indisponible, lecture ou
/// écriture en échec), le site n'est pas autorisé : la confirmation est redemandée.
@MainActor
final class TrustedSitesStore: TrustedSiteRemembering {
    enum StoreError: Error, Equatable {
        case storageUnavailable
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Triva",
        category: "TrustedSitesStore"
    )

    private let storage: TrivaStorage

    init(storage: TrivaStorage) {
        self.storage = storage
    }

    var trustedHosts: Set<String> {
        guard let context = storage.context else { return [] }
        do {
            return Set(try context.fetch(FetchDescriptor<StoredTrustedSite>()).map(\.host))
        } catch {
            Self.log(error, operation: "lecture")
            return []
        }
    }

    /// Retient un hôte venu de `ExternalLinkDecision.rememberableHost(of:)`. Un échec n'empêche pas d'ouvrir le lien :
    /// la confirmation sera simplement redemandée.
    func trust(_ host: String) {
        guard let context = storage.context, !trustedHosts.contains(host) else { return }
        context.insert(StoredTrustedSite(host: host))
        do {
            try save(context)
        } catch {
            Self.log(error, operation: "ajout")
        }
    }

    /// Objet par objet : c'est ce qui se propage à iCloud quand la synchronisation est allumée.
    func deleteAll() throws {
        guard let context = storage.context else { throw StoreError.storageUnavailable }
        for site in try context.fetch(FetchDescriptor<StoredTrustedSite>()) {
            context.delete(site)
        }
        try save(context)
    }

    /// Contexte partagé avec l'historique et les favoris : une écriture refusée ne doit pas y rester en attente.
    private func save(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Code d'erreur seulement : la description d'une erreur de la base pourrait citer un site.
    private static func log(_ error: any Error, operation: String) {
        let failure = error as NSError
        logger.error("Sites autorisés, \(operation, privacy: .public) : \(failure.domain, privacy: .public) \(failure.code, privacy: .public)")
    }
}
