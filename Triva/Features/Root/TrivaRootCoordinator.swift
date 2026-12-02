//
//  TrivaRootCoordinator.swift
//  Triva
//
//  Created by ben podrojsky on 31/10/2026.
//

import Foundation
import OSLog
import SwiftUI

/// Coordination des cinq espaces d'UNE fenêtre (mission I4b) : la destination
/// affichée, et les actions qui font passer d'un espace à l'autre — ouvrir
/// dans la Recherche une conversation de la Bibliothèque ou d'un favori,
/// « Chercher dans Triva » depuis Découvrir, aller configurer une clé API.
///
/// ## Pourquoi un objet, et pas un empilement de bindings
/// Chaque action entre écrans touche DEUX choses à la fois : la destination et
/// l'état de la Recherche (charger une conversation, remplir la barre de
/// saisie). Avec des bindings, la coquille passerait `selection` et la session
/// à chaque espace, et l'ordre des opérations — créer le chat s'il n'a jamais
/// été affiché, PUIS charger, PUIS basculer — se disperserait dans des
/// closures de vue que rien ne teste. Ici, un seul objet détient ce que ces
/// actions manipulent ensemble (la destination, la `SearchSession`, le modèle
/// de Découvrir) et chaque action est une méthode testée sans interface
/// (`TrivaRootCoordinatorTests`). Les espaces, eux, ne connaissent que leurs
/// closures (`onOpenConversation`, `onSearch`…) : ils restent réutilisables et
/// prévisualisables seuls.
///
/// ## Durée de vie : celle de la coquille, donc du moteur IA
/// Créé par `TrivaRootShell` (un `@State`), lui-même reconstruit à chaque
/// changement de moteur (`.id(selected)` dans `TrivaRootView`, bug 10). Donc
/// un coordinateur par fenêtre ET par moteur :
/// - la session n'est jamais remplacée sous les pieds d'une vue : le moteur
///   affiché par le badge reste celui qui répond ;
/// - deux fenêtres (Mac ⌘N, iPad Split View / Stage Manager) ont chacune leur
///   destination, leur conversation, leur brouillon et leur sujet Découvrir.
///   Seuls les STORES sont communs (`TrivaSharedStores`) ;
/// - écart assumé : un changement de moteur ramène la fenêtre sur Recherche et
///   jette le contenu déjà chargé de Découvrir (rechargé à la visite
///   suivante). C'était déjà le cas avant I4b (la destination était un
///   `@State` du shell), l'événement est rare et remet de toute façon la
///   conversation à zéro (décision de Ben, 2026-10-04).
///
/// L'init n'a aucun effet de bord (ni réseau, ni lecture de store, ni
/// création de `ChatViewModel`) : `State(initialValue:)` réévalue l'expression
/// à chaque reconstruction de la vue parente et ne garde que la PREMIÈRE
/// instance, les suivantes doivent donc ne rien coûter.
@Observable
@MainActor
final class TrivaRootCoordinator {
    /// Destination affichée par la fenêtre. Recherche au lancement, sur une
    /// conversation vierge (décision 1 de Ben) : les anciennes sont dans la
    /// Bibliothèque, rien n'est rouvert automatiquement.
    var selection: TrivaRootDestination = .search

    /// Pile de navigation des Réglages de cette fenêtre. Détenue ici pour
    /// qu'une action d'un autre espace puisse ouvrir un écran précis des
    /// Réglages (`showSearchKeys()`) : en présentation sidebar, `SettingsView`
    /// n'existe même pas tant qu'on n'est pas sur cette destination. La barre
    /// d'onglets garde l'écran poussé d'une destination à l'autre, comme chaque
    /// onglet garde sa pile ; en sidebar, la colonne commune le referme (constaté,
    /// QA Q1). `NavigationPath`, pas `[SettingsRoute]` : voir le détail de
    /// `TrivaRootShell.splitView`.
    var settingsPath = NavigationPath()

    /// Pile des Favoris (détail ouvert), détenue ici pour la même raison que `settingsPath` : plier
    /// ou déplier l'iPhone Duo remplace `FavoritesView` (onglets <-> barre latérale), et le favori
    /// ouvert doit le rester (mission I1). `NavigationPath`, comme `settingsPath`.
    var favoritesPath = NavigationPath()

    /// Feuille des Réglages ouverte (choix du moteur, clés API) et moteur confirmé dans cette
    /// feuille, pas encore appliqué : mêmes raisons que `favoritesPath` (mission I1).
    var settingsSheet: SettingsSheet?
    var settingsPendingEngine: AIEngineOption?

    /// L'appareil a une charnière (iPhone Duo), tenu à jour par `observesDeviceHinge` (mission I2). Faux sur
    /// iPad, Mac et iPhone ordinaire : rien ne change alors, quelle que soit la largeur.
    var hasHinge = false

    /// Barre latérale visible ou non (`NavigationSplitView(columnVisibility:)`). Détenue ici : un pliage
    /// remplace la coquille, le choix de l'utilisateur doit survivre.
    var columnVisibility: NavigationSplitViewVisibility = .all

    /// Favori affiché dans le volet de droite (Duo déplié), `nil` : aucun. Gardé en phase avec `favoritesPath`
    /// par `FavoritesView` : la route poussée et ce volet sont la MÊME sélection, vue de deux manières.
    var favoritesSelection: UUID?

    /// Faux tant que la barre latérale n'a pas été masquée à l'arrivée du Duo (déplié ou non) : ne se fait qu'UNE fois.
    @ObservationIgnored private var didApplyInitialSidebar = false

    /// Session de la Recherche (conversation en cours, brouillon de la barre
    /// de saisie, caches du moteur). Une seule pour toute la vie du
    /// coordinateur : voir « Durée de vie ».
    let session: SearchSession

    /// Modèle de Découvrir, UN par coordinateur, donc par fenêtre (le sujet
    /// sélectionné est propre à chacune). Détenu ici plutôt que dans la vue : un
    /// chargement ne doit pas repartir à chaque retour sur l'onglet (voir la
    /// documentation de `DiscoverViewModel`).
    let discover: DiscoverViewModel

    /// Ce que montre cette fenêtre, pour `WindowGroup(for:)` (chantier 2.2, « une recherche = une
    /// fenêtre »). Suit la session dans les deux sens : voir `TrivaRootCoordinator+Windows.swift`.
    /// Jamais de texte de question ici, seulement des identifiants.
    var windowTarget: TrivaWindowTarget = .freshSearch()

    /// Édition > « Rechercher dans l'historique » (⌘F) demandé : la Bibliothèque met le curseur dans son champ
    /// de recherche puis remet ce drapeau à `false` (voir `TrivaRootCoordinator+Commands.swift`).
    var isHistorySearchRequested = false

    /// Titre de la fenêtre de recherche : celui de la conversation affichée, « Nouvelle recherche » sinon.
    var searchTitle = TrivaRootCoordinator.newSearchTitle

    /// Ferme ce que la COQUILLE présente par-dessus la fenêtre et que le coordinateur ne détient pas (le choix du moteur,
    /// état de `TrivaRootView`). Posée par la coquille ; appelée par `closePresentations()`.
    @ObservationIgnored var dismissShellPresentations: (@MainActor () -> Void)?

    /// Signal de fermeture des présentations locales aux écrans (Coup d'œil…), voir `PresentationDismissal`.
    @ObservationIgnored let presentationDismissal = PresentationDismissal()

    /// Identité de CETTE fenêtre dans le registre des conversations affichées.
    /// Démarre la dictée de la fenêtre quand une route du système la demande (« Question à la voix », chantier 2.7).
    /// Les tests y mettent un faux : le vrai ouvrirait le micro.
    @ObservationIgnored var dictationStarter: @MainActor (DictationController) -> Void = { $0.startFromSystem() }

    @ObservationIgnored let windowID = UUID()
    @ObservationIgnored let windowRegistry: WindowConversationRegistry

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Triva",
        category: "TrivaRootCoordinator"
    )

    /// - Parameters:
    ///   - engine: moteur de la fenêtre, figé dans la session (bug 10).
    ///   - stores: instances UNIQUES de l'app, jamais recréées ici.
    ///   - discoverFetcher: lecteur de flux de Découvrir ; les tests y mettent un faux (aucun réseau).
    ///   - windowRegistry: registre des conversations affichées par les fenêtres de l'app ; les tests passent le leur.
    init(
        engine: AIEngineOption,
        stores: TrivaSharedStores,
        discoverFetcher: any FeedFetching = HTTPFeedFetcher(),
        windowRegistry: WindowConversationRegistry = .shared
    ) {
        self.windowRegistry = windowRegistry
        let session = SearchSession(engine: engine, stores: stores)
        self.session = session
        // Une réponse qui continue en arrière-plan écrit encore dans SA conversation : le registre la
        // compte comme tenue par cette fenêtre (voir `WindowConversationRegistry`).
        windowRegistry.setBackgroundConversations({ [weak session] in
            session?.chatViewModel?.backgroundConversationIDs ?? []
        }, in: windowID)
        // Découvrir lit des flux RSS/Atom publics (plus de SearXNG : le budget des
        // instances publiques ne suffisait pas, mesure T1). Il ne dépend plus de la
        // liste d'instances, seulement de la session pour savoir quand elle se termine.
        //
        // `weak` : le chargement est une `Task` détenue par le modèle de
        // Découvrir, qui survit à la vue. Une capture forte garderait la
        // session — conversation et modèle MLX préparé compris, plusieurs Go —
        // en vie jusqu'à la fin des requêtes après la fermeture de la fenêtre.
        // Tâche 1.16 : hors connexion, Découvrir n'envoie aucune requête et montre son cache.
        let connectivity = session.connectivity
        self.discover = DiscoverViewModel(cache: stores.discoverCache, isOffline: { connectivity.isOffline }, loadContent: { [weak session] onTopicFinished in
            guard session != nil else { throw SearchSessionError.sessionEnded }
            return await DiscoverService(fetcher: discoverFetcher)
                .fetchTrending(onTopicFinished: onTopicFinished)
        })
        // Une autre fenêtre demande cette conversation : la fenêtre qui la tient passe devant (`focusHolder`) et
        // l'affiche sur la Recherche, même si elle était sur la Bibliothèque ou montrait un autre fil.
        windowRegistry.setRevealAction({ [weak self] id in self?.revealConversation(id) }, in: windowID)
    }

    // MARK: - Actions entre espaces

    /// Bibliothèque > une conversation, ou Favoris > « Ouvrir la
    /// conversation » : la rouvre dans la Recherche et y bascule.
    ///
    /// Le `ChatViewModel` est créé ici s'il n'existe pas encore : sur iPad ou
    /// Mac, on peut très bien ouvrir la Bibliothèque avant d'avoir jamais
    /// affiché la Recherche, et `ensureChatViewModel()` n'est sinon appelé
    /// qu'à son apparition. Sans cela, le chargement tomberait dans le vide.
    ///
    /// La bascule a lieu MÊME si le chargement échoue (conversation supprimée
    /// entre-temps, base illisible) : le chat affiche alors l'erreur de
    /// persistance (`persistenceErrorDescription`, p. ex. « Cette
    /// conversation n'existe plus. ») et garde le fil en cours. Rester sur la
    /// Bibliothèque sans rien dire serait un bouton qui ne fait rien.
    ///
    /// Rouvrir une conversation remplace le fil affiché, mais une réponse en
    /// cours dans cette fenêtre CONTINUE en arrière-plan et finit dans SA
    /// conversation (décision R3-2 de Ben, `ChatViewModel+Background`).
    func openConversation(id: UUID) {
        session.ensureChatViewModel()
        session.chatViewModel?.loadConversation(id: id)
        selection = .search
        syncWindowTarget()
    }

    /// Découvrir > « Chercher dans Triva » : remplit la barre de saisie de la
    /// Recherche avec le titre de l'article, puis y bascule. La question n'est
    /// PAS envoyée : l'utilisateur peut la préciser avant (mission I4b,
    /// « requête pré-remplie »).
    ///
    /// Écart assumé avec la version web d'origine : elle envoie aussitôt `Summary: <url>`, que
    /// son action `scrapeURL` sait résumer. Triva n'a pas cette action — une
    /// URL brute envoyée à SearXNG ne trouverait que la page elle-même — d'où
    /// le titre, la meilleure requête de recherche dont on dispose.
    ///
    /// Le brouillon en cours est remplacé : c'est ce que demande ce geste
    /// explicite. Un titre vide (jamais affiché, en pratique) ne l'efface pas.
    func search(_ article: DiscoverArticle) {
        let query = Self.searchQuery(for: article)
        if !query.isEmpty {
            session.draft.text = query
        }
        selection = .search
    }

    /// Recherche > « Configurer une clé API » (moteur cloud sans fournisseur
    /// choisi) : les Réglages de la MÊME fenêtre, où se trouvent « Gérer les
    /// clés API » et « Fournisseur et modèle ». Sur leur écran racine : ces
    /// deux lignes ne seraient pas visibles sous un écran resté poussé.
    func showSettings() {
        settingsPath = NavigationPath()
        selection = .settings
    }

    /// Recherche > « Ajouter une clé de recherche » (toutes les sources ont
    /// échoué, voir `SearchKeyInvitationView`) : l'écran des clés de recherche,
    /// dans les Réglages de la MÊME fenêtre. Le retour mène à leur racine,
    /// comme si on y était arrivé à la main.
    func showSearchKeys() {
        settingsPath = NavigationPath([SettingsRoute.searchKeys])
        selection = .settings
    }

    /// Bibliothèque : une conversation vient d'être supprimée dans cette
    /// fenêtre. Si c'est celle du fil, le chat repart à neuf.
    func conversationWasDeleted(id: UUID) {
        session.chatViewModel?.conversationWasDeleted(id: id)
    }

    /// L'historique a changé, dans n'importe quelle fenêtre : appelée par la
    /// coquille à chaque `ChatHistoryStore.revision`.
    ///
    /// `onConversationDeleted` ne couvre que la Bibliothèque de CETTE fenêtre,
    /// et pas « Tout effacer ». Une suppression faite ailleurs (autre fenêtre
    /// Mac ou iPad) laisserait sinon ici un fil qui n'existe plus : le
    /// prochain envoi créerait une NOUVELLE conversation ne contenant que la
    /// dernière question, sous des messages affichés qui ne seraient plus
    /// enregistrés nulle part.
    ///
    /// Seule une absence CONSTATÉE vide le fil. Base INDISPONIBLE (`storageUnavailable`) : cas de la
    /// réouverture ratée après « Tout effacer », la base est vide sur disque, le fil est vidé aussi. Une
    /// autre lecture qui échoue (base momentanément illisible) ne prouve rien : vider le fil sur une
    /// erreur passagère ferait perdre ce que l'utilisateur est en train de
    /// lire. L'erreur est journalisée, et le prochain envoi la remontera dans
    /// le chat s'il échoue à son tour (`persistenceErrorDescription`).
    func historyDidChange() {
        // Quoi qu'il arrive ci-dessous (fil vidé, titre renommé), la cible de la fenêtre doit suivre.
        defer { syncWindowTarget(refreshTitle: true) }
        guard let chatViewModel = session.chatViewModel,
              let conversationID = chatViewModel.currentConversationID else { return }
        let stillExists: Bool
        do {
            stillExists = try session.stores.chatHistory.conversation(with: conversationID) != nil
        } catch ChatHistoryStoreError.storageUnavailable {
            // Base indisponible (réouverture échouée après « Tout effacer » : la base est vide sur disque) :
            // le fil affiché n'existe plus nulle part et rien ne pourra le réenregistrer. On le vide ; l'écran
            // d'erreur de base, déjà existant, dit pourquoi.
            Self.logger.error("Base indisponible, fil vidé")
            chatViewModel.conversationWasDeleted(id: conversationID)
            return
        } catch {
            Self.logger.error("Historique illisible, fil conservé : \(String(describing: error), privacy: .private)")
            return
        }
        guard !stillExists else { return }
        chatViewModel.conversationWasDeleted(id: conversationID)
    }

    /// Masque la barre latérale dès que l'appareil se révèle à charnière (`DuoPaneLayout.initialSidebarHidden`),
    /// UNE seule fois : ensuite le choix de l'utilisateur est respecté, même si l'appareil se plie, se déplie ou
    /// pivote (la visibilité vit ici, au-dessus du choix onglets / barre latérale, donc survit au pli).
    /// - Returns: `true` quand la barre vient d'être masquée (pour les tests).
    @discardableResult
    func applyInitialSidebarIfNeeded() -> Bool {
        guard !didApplyInitialSidebar, DuoPaneLayout.initialSidebarHidden(hasHinge: hasHinge) else { return false }
        didApplyInitialSidebar = true
        columnVisibility = .detailOnly
        return true
    }

    /// Fenêtre fermée ou coquille reconstruite : elle n'affiche plus rien.
    isolated deinit {
        windowRegistry.remove(window: windowID)
    }

    // MARK: - Règles pures

    /// Requête tirée d'un article : son titre, blancs fusionnés comme à
    /// l'affichage (`DiscoverArticlePresentation.displayText`) — les titres
    /// SearXNG gardent souvent les retours à la ligne de leur HTML.
    static func searchQuery(for article: DiscoverArticle) -> String {
        DiscoverArticlePresentation.displayText(article.title)
    }
}
