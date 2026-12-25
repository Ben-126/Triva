//
//  TrivaModelContainer.swift
//  Triva
//
//  Created by ben podrojsky on 24/09/2026.
//

import Foundation
import SwiftData

/// Erreurs de création du conteneur SwiftData.
///
/// L'erreur SwiftData sous-jacente n'est pas conservée telle quelle : elle
/// n'est ni `Sendable` ni `Equatable`, donc intestable et impossible à faire
/// traverser une frontière d'isolation. On garde sa description, ce qui suffit
/// au diagnostic. Aucune clé BYOK n'entre dans cette couche, mais on applique
/// le même principe de prudence que `ChatViewModel.userFacingMessage(for:)` :
/// ce texte technique n'est pas destiné à être affiché brut à l'utilisateur.
nonisolated enum TrivaModelContainerError: Error, Sendable, Equatable {
    /// Le conteneur n'a pas pu être créé : fichier illisible, schéma
    /// incompatible avec le store existant, disque plein…
    case creationFailed(String)

    /// Détail réservé aux logs et aux tests, jamais à l'UI.
    var diagnosticDescription: String {
        switch self {
        case .creationFailed(let reason):
            return "Création du conteneur SwiftData impossible : \(reason)"
        }
    }
}

/// Propriétaire unique du conteneur SwiftData de l'app (1.9).
///
/// ## Un seul conteneur, pour toute la base locale
/// Un `ModelContainer` doit être créé **une seule fois** par lancement : en
/// créer deux sur le même fichier SQLite revient à ouvrir deux stores
/// concurrents dont les objets ne se voient pas entre eux, et dont les
/// écritures se marchent dessus. D'où le `shared` paresseux ci-dessous.
///
/// Ce conteneur n'appartient pas à l'historique, il appartient à l'app :
/// l'agent des Favoris (1.10) l'étendra en ajoutant son modèle à `models`.
/// Surtout **ne pas créer un second `ModelContainer`**, sinon les favoris et
/// l'historique vivraient dans deux fichiers qui s'ignorent, et un favori ne
/// pourrait plus référencer la conversation qu'il marque.
///
/// ## Isolation
/// `@MainActor` explicite, pour deux raisons : (1) le seul contexte utilisé par
/// l'app est `container.mainContext`, que le SDK déclare `@MainActor` — rendre
/// la fabrique `nonisolated` inviterait à créer le conteneur depuis une tâche
/// d'arrière-plan puis à toucher `mainContext` depuis celle-ci ; (2)
/// `sharedResult` est un état global paresseux, et l'isoler au main actor est
/// la façon la plus simple de le rendre sûr en mode de langage Swift 6 sans
/// aucune échappatoire de type `nonisolated(unsafe)`.
///
/// À l'inverse, les modèles (`StoredConversation` & co.) sont `nonisolated` :
/// justification complète en tête de `ChatHistoryModels.swift`.
///
/// ## Stockage local par défaut, iCloud prêt à brancher (chantier 2.3)
/// `cloudKitDatabase: .none` est explicite et non un défaut subi : la
/// synchronisation iCloud privée est un opt-in (décision de Ben, plan 1.9), et
/// `.private(id)` n'est utilisé que si `CloudSyncMode` le décide, donc jamais tant que
/// `CloudSyncConfiguration.containerIdentifier` est `nil`. De même `groupContainer: .none` :
/// aucune extension ni widget système ne partage cette base aujourd'hui, et un
/// app group demanderait un entitlement supplémentaire pour rien.
@MainActor
enum TrivaModelContainer {
    /// Nom logique de la configuration, qui détermine le nom du fichier sur
    /// disque.
    ///
    /// Volontairement neutre, et non « ChatHistory » : le même fichier
    /// accueillera les favoris (1.10) et tout ce que la V1 ajoutera. **Figé à
    /// partir du premier build livré** : le changer ensuite ferait repartir
    /// l'utilisateur d'une base vide, sans message d'erreur ni moyen de
    /// récupérer l'ancien fichier depuis l'app.
    static let configurationName = "TrivaLocalStore"

    /// Modèles composant le schéma. **C'est ici qu'un nouveau `@Model`
    /// s'ajoute** — un modèle absent de cette liste existe en Swift mais
    /// n'existe pas en base, et toute insertion le concernant échoue.
    ///
    /// Propriété **calculée** et non stockée : un tableau statique de
    /// métatypes serait un état global de plus à justifier, alors qu'on veut
    /// juste une liste reconstruite au point d'appel (deux appels par
    /// lancement au maximum).
    static var models: [any PersistentModel.Type] {
        [
            StoredConversation.self,
            StoredMessage.self,
            StoredSource.self,
            // Favoris (1.10) : dans le MÊME schéma et donc le même fichier que
            // l'historique, sans aucune relation vers lui (copie autonome,
            // justifiée en tête de `FavoriteModels.swift`).
            StoredFavorite.self,
            StoredFavoriteSource.self,
            // Sites autorisés (lot cyber C7) : une entité de plus, sans relation. Migration légère automatique.
            StoredTrustedSite.self,
        ]
    }

    /// Stockage de l'app, ouvert à la première utilisation : UN seul pour toute
    /// l'app, que se partagent l'historique et les favoris.
    ///
    /// Si la base sur disque est inutilisable (fichier corrompu, schéma
    /// incompatible après une mise à jour, disque verrouillé), l'app ne bascule
    /// PLUS en silence sur un conteneur en mémoire (décision de Ben, K8) :
    /// l'ouverture est retentée plusieurs fois, puis `TrivaStorage` passe à
    /// `.unavailable`, la Bibliothèque et les Favoris affichent une erreur avec
    /// « Réessayer », et rien n'est écrit dans le vide. L'app reste utilisable
    /// pour la recherche. Le fichier sur disque n'est jamais touché.
    ///
    /// Mode de synchronisation au lancement (chantier 2.3) : `.localOnly` tant que
    /// `CloudSyncConfiguration.containerIdentifier` est `nil`, quelle que soit la préférence.
    static let sharedStorage = TrivaStorage(
        modeOpener: { try makeOnDisk(mode: $0) },
        initialMode: CloudSyncMode.launchMode(
            containerID: CloudSyncConfiguration.containerIdentifier,
            userWantsSync: CloudSyncPreference().isEnabled
        )
    )

    /// Conteneur persistant sur disque, celui de l'utilisateur.
    static func makeOnDisk(mode: CloudSyncMode = .localOnly) throws -> ModelContainer {
        try make(isStoredInMemoryOnly: false, mode: mode)
    }

    /// Conteneur **en mémoire**, à utiliser par TOUS les tests.
    ///
    /// Chaque appel construit un `ModelContainer` neuf, donc son propre store,
    /// **même si le nom de configuration est identique** : deux conteneurs en
    /// mémoire créés sous `configurationName` ne se voient pas l'un l'autre
    /// (comportement vérifié à l'exécution, et re-vérifié par le premier test
    /// de `ChatHistoryStoreTests` parce que tous les autres en dépendent).
    /// Aucun test ne touche donc jamais le fichier réel de l'utilisateur, et
    /// aucun ne peut polluer un autre.
    static func makeInMemory() throws -> ModelContainer {
        try make(isStoredInMemoryOnly: true)
    }

    /// Base CloudKit correspondant au mode : `.none` en local, `.private(id)` en synchronisation (chantier 2.3).
    /// **Même fichier, même `configurationName`** dans les deux cas : changer de mode ne déplace rien.
    static func cloudKitDatabase(for mode: CloudSyncMode) -> ModelConfiguration.CloudKitDatabase {
        switch mode {
        case .localOnly: .none
        case .iCloud(let containerID): .private(containerID)
        }
    }

    /// Configuration du conteneur. Interne pour que les tests vérifient le choix de la base SANS ouvrir de conteneur
    /// iCloud (impossible sans entitlement).
    static func configuration(mode: CloudSyncMode, isStoredInMemoryOnly: Bool) -> ModelConfiguration {
        ModelConfiguration(
            configurationName,
            schema: Schema(models),
            isStoredInMemoryOnly: isStoredInMemoryOnly,
            allowsSave: true,
            groupContainer: .none,
            cloudKitDatabase: cloudKitDatabase(for: mode)
        )
    }

    private static func make(isStoredInMemoryOnly: Bool, mode: CloudSyncMode = .localOnly) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration = configuration(mode: mode, isStoredInMemoryOnly: isStoredInMemoryOnly)

        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            throw TrivaModelContainerError.creationFailed(String(describing: error))
        }
    }
}
