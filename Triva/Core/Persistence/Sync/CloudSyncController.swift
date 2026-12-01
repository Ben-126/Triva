//
//  CloudSyncController.swift
//  Triva
//
//  Chantier 2.3 (mission K2).
//

import Foundation
import OSLog

/// Ce que le contrôleur demande aux favoris après un changement venu d'iCloud.
@MainActor
protocol DuplicateRemoving {
    /// Supprime les doublons et renvoie leur nombre.
    @discardableResult
    func removeDuplicates() throws -> Int
}

/// Chef d'orchestre de la synchronisation iCloud : lit l'état du compte, choisit le mode (`CloudSyncMode.resolve`),
/// fait rouvrir la base par `TrivaStorage`, et traite les changements venus des autres appareils.
///
/// ## Inerte tant que `containerIdentifier == nil`
/// `start()` ne fait alors RIEN (aucune tâche, aucun observateur de compte) et ne crée aucun fournisseur d'état de
/// compte : aucun `CKContainer` n'existe. `setSyncEnabled` refuse.
///
/// ## Choix produit (Ben, 2026-11-26)
/// Arrêter la synchronisation GARDE la copie iCloud : on rouvre simplement la base en local, aucune suppression.
/// « Tout effacer » avec la synchro allumée efface partout : voir `LocalDataEraser`.
@MainActor
@Observable
final class CloudSyncController {
    enum ChangeError: Error, Equatable {
        /// Aucun conteneur iCloud dans ce build.
        case unavailable
        /// Le compte iCloud ne permet pas de synchroniser (état donné).
        case accountUnavailable(CloudAccountState)
        /// La base n'a pas pu être rouverte dans le nouveau mode ; l'ancien est rétabli.
        case reopenFailed(String)
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Triva",
        category: "CloudSync"
    )

    /// Instance de l'app, liée au stockage partagé. Inerte tant que `CloudSyncConfiguration.containerIdentifier` est `nil`.
    /// Créée à la demande, à la première lecture (aucune ouverture de base ici : le stockage est déjà ouvert).
    static let shared = CloudSyncController(
        storage: TrivaModelContainer.sharedStorage,
        deduplicator: nil
    )

    /// Retire les doublons de favoris après un import. Branché par l'app sur son `FavoritesStore`.
    var deduplicator: (any DuplicateRemoving)?

    let isAvailable: Bool
    private(set) var accountState: CloudAccountState = .undetermined

    private let storage: TrivaStorage
    private let preference: CloudSyncPreference
    private let containerIdentifier: String?
    private let monitor: CloudSyncEventMonitor
    private let center: NotificationCenter
    private let makeAccountProvider: (String?) -> (any CloudAccountStatusProviding)?

    private var accountProvider: (any CloudAccountStatusProviding)?
    private var accountObserver: (any NSObjectProtocol)?
    private var remoteObserver: RemoteChangeObserver?
    private var started = false

    isolated deinit {
        if let accountObserver { center.removeObserver(accountObserver) }
    }

    init(
        storage: TrivaStorage,
        deduplicator: (any DuplicateRemoving)?,
        preference: CloudSyncPreference = CloudSyncPreference(),
        containerIdentifier: String? = CloudSyncConfiguration.containerIdentifier,
        monitor: CloudSyncEventMonitor = .shared,
        center: NotificationCenter = .default,
        makeAccountProvider: @escaping (String?) -> (any CloudAccountStatusProviding)? = { CloudAccountStatusProviders.make(containerIdentifier: $0) }
    ) {
        self.storage = storage
        self.deduplicator = deduplicator
        self.preference = preference
        self.containerIdentifier = containerIdentifier
        self.monitor = monitor
        self.center = center
        self.makeAccountProvider = makeAccountProvider
        self.isAvailable = containerIdentifier?.isEmpty == false
        monitor.onImportSucceeded = { [weak self] in self?.handleRemoteChange() }
    }

    /// Souhait actuel de l'utilisateur.
    var userWantsSync: Bool { preference.isEnabled }

    /// Démarre le suivi du compte et des changements distants. Sans conteneur : ne fait rien.
    func start() async {
        guard isAvailable, !started else { return }
        started = true
        accountProvider = makeAccountProvider(containerIdentifier)
        guard let provider = accountProvider else { return }
        accountObserver = center.addObserver(forName: provider.changeNotificationName, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.accountDidChange() }
        }
        remoteObserver = RemoteChangeObserver(center: center) { [weak self] in self?.handleRemoteChange() }
        await refreshAccount()
    }

    private func accountDidChange() {
        Task { await refreshAccount() }
    }

    /// Relit l'état du compte et ajuste le mode de la base.
    func refreshAccount() async {
        guard let provider = accountProvider else { return }
        accountState = await provider.status()
        let target = CloudSyncMode.resolve(
            containerID: containerIdentifier,
            userWantsSync: preference.isEnabled,
            account: accountState
        )
        do {
            try storage.applySyncMode(target)
        } catch {
            Self.logger.error("Mode de synchronisation non appliqué : \(String(describing: error), privacy: .private)")
        }
    }

    /// Allume ou éteint la synchronisation. Allumer exige un compte disponible ; si la réouverture échoue, la
    /// préférence revient à son ancienne valeur. Éteindre ne supprime rien (la copie iCloud reste).
    func setSyncEnabled(_ enabled: Bool) async throws(ChangeError) {
        guard isAvailable else { throw .unavailable }
        if accountProvider == nil { await start() }
        guard let provider = accountProvider else { throw .unavailable }
        let previous = preference.isEnabled
        if enabled {
            accountState = await provider.status()
            guard accountState == .available else { throw .accountUnavailable(accountState) }
        }
        let target = CloudSyncMode.resolve(containerID: containerIdentifier, userWantsSync: enabled, account: accountState)
        do {
            try storage.applySyncMode(target)
        } catch {
            preference.isEnabled = previous
            throw .reopenFailed(String(describing: error))
        }
        preference.isEnabled = enabled
    }

    /// Des données d'un autre appareil sont arrivées : rafraîchir les vues et retirer les doublons de favoris.
    func handleRemoteChange() {
        storage.noteRemoteChange()
        do {
            try deduplicator?.removeDuplicates()
        } catch {
            Self.logger.error("Doublons de favoris non retirés : \(String(describing: error), privacy: .private)")
        }
    }
}
