//
//  TrivaRootView.swift
//  Triva
//
//  Created by ben podrojsky on 16/09/2026.
//

import CoreSpotlight
import OSLog
import SwiftUI

/// Les espaces de premier niveau de l'app (V1). L'ordre des `allCases` est
/// celui de la barre d'onglets et de la sidebar : "Recherche" d'abord parce
/// que c'est la raison d'être de l'app, "Réglages" en dernier parce que c'est
/// la seule destination qu'on visite ponctuellement.
///
/// Type volontairement pur (aucune dépendance SwiftUI) : c'est ce qui permet
/// de tester l'ordre et les libellés sans lancer d'UI.
enum TrivaRootDestination: String, CaseIterable, Identifiable, Hashable, Sendable {
    case search
    case discover
    case library
    case favorites
    case settings

    var id: String { rawValue }

    /// Libellés courts en français (DESIGN.md : phrases courtes, zéro
    /// remplissage). "Découvrir" plutôt que "Discover" (le nom de la
    /// fonctionnalité dans la version web d'origine) : c'est un libellé visible par l'utilisateur,
    /// il suit donc la règle de langue du reste de l'app.
    var title: String {
        switch self {
        case .search: String(localized: "Recherche", comment: "Nom commun, pas un verbe. Trois usages : destination où l'on pose des questions à Triva (barre latérale, onglets, menu Aller), paramètre de l'action « Chercher dans l'historique » (le texte à chercher), titre de section des Réglages (où partent les recherches web : clés de recherche, instances).")
        case .discover: String(localized: "Découvrir", comment: "Nom de l'espace qui propose des articles d'actualité à découvrir : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet. Nom de fonction, pas une action.")
        case .library: String(localized: "Bibliothèque", comment: "Nom de l'espace qui liste les conversations passées (l'historique) : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet.")
        case .favorites: String(localized: "Favoris", comment: "Nom de l'espace qui liste les réponses que l'utilisateur a marquées d'une étoile : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet.")
        case .settings: String(localized: "Réglages", comment: "Les Réglages de Triva, pas l'app Réglages du système. Sert de destination (barre latérale, onglets) et de titre de l'écran.")
        }
    }

    /// SF Symbols sobres et littéraux (DESIGN.md : jamais d'emoji, et pas de
    /// symbole "magique" type `sparkles` qui ferait immédiatement "app IA
    /// générée"). Chaque symbole décrit le contenu réel de la destination, pas
    /// une ambiance.
    var systemImage: String {
        switch self {
        case .search: "magnifyingglass"
        case .discover: "newspaper"
        case .library: "clock"
        case .favorites: "star"
        case .settings: "gearshape"
        }
    }
}

/// Les deux présentations possibles de la coquille de navigation racine.
///
/// Extrait de la vue pour rester testable : c'est la seule règle d'adaptation
/// de l'app, et elle doit être vérifiable sans lancer d'interface.
enum TrivaRootNavigationStyle: Sendable, Equatable {
    /// Barre d'onglets en bas — iPhone, et iPad/Mac en fenêtre étroite.
    case tabs
    /// `NavigationSplitView` avec sidebar — iPad en `regular` et macOS.
    case sidebar

    /// Décision validée avec Ben : onglets uniquement en `compact`, sidebar
    /// partout ailleurs. Le cas `nil` (aucune classe de taille fournie par
    /// l'environnement, ce qui arrive sur macOS) est traité comme `regular` :
    /// une fenêtre Mac n'est jamais une barre d'onglets iPhone.
    static func preferred(for horizontalSizeClass: UserInterfaceSizeClass?) -> TrivaRootNavigationStyle {
        horizontalSizeClass == .compact ? .tabs : .sidebar
    }
}

/// Racine réelle de l'app : ce qu'une fenêtre affiche.
///
/// Deux états seulement, volontairement exclusifs :
/// 1. aucun moteur IA choisi -> `AIEngineSelectionView` en plein écran, sans
///    onglets ni sidebar. Choisir son moteur est un préalable, pas une
///    destination : montrer "Découvrir" ou "Favoris" avant ce choix
///    proposerait des espaces qui ne peuvent rien produire.
/// 2. moteur choisi -> `TrivaRootShell`, la coquille à 5 destinations.
///
/// « Changer de moteur » (depuis la Recherche) présente l'écran de choix PAR-
/// DESSUS la coquille — plein écran sur iPhone et iPad, feuille sur Mac — au
/// lieu de la remplacer. Remplacée, la coquille était démontée : « Annuler »
/// la reconstruisait à neuf, conversation en cours, onglet et contenu de
/// Découvrir perdus pour un choix abandonné. Seul un moteur DIFFÉRENT
/// confirmé la reconstruit désormais (`.id(selected)`).
///
/// Ne crée aucun store : `TrivaApp` les crée une seule fois
/// (`TrivaSharedStores`) et chaque fenêtre reçoit les mêmes instances. Le
/// moteur IA en fait partie depuis le bug 10 : quand il avait encore un
/// `AIEngineSettingsStore` par fenêtre (`@State` ici), deux fenêtres pouvaient
/// afficher et utiliser deux moteurs différents, et la fenêtre Réglages macOS
/// n'aurait pas su laquelle modifier.
struct TrivaRootView: View {
    /// Stores uniques de l'app, jamais recréés par une fenêtre.
    let stores: TrivaSharedStores

    /// « Changer de moteur » demandé dans CETTE fenêtre. État local
    /// volontairement, et non `selectedOption = nil` : le store est partagé,
    /// le vider ferait basculer TOUTES les fenêtres sur l'écran de choix,
    /// conversations comprises (et, avant la coquille V1, quand l'envoi
    /// relisait un store neuf, faisait échouer celui des autres fenêtres avec
    /// « Aucun moteur IA sélectionné »). Ici, les autres fenêtres gardent le
    /// moteur en vigueur tant qu'un nouveau n'est pas confirmé, puis basculent
    /// toutes ensemble.
    @State private var isChoosingEngine = false

    /// Moteur choisi à la première étape du premier lancement, pas encore enregistré (voir
    /// `firstLaunch`). Local à la fenêtre : tant que l'étape de clé n'est pas passée, rien n'est
    /// écrit dans le store partagé.
    @State private var pendingEngine: AIEngineOption?

    /// « Triva répond avec une IA » déjà vu (mission C3, AI Act art. 50(1)) : UN drapeau pour toute
    /// l'app, partagé par les fenêtres. Faux, l'écran passe avant tout le reste, y compris pour
    /// quelqu'un qui avait déjà choisi un moteur avant cette version.
    @AppStorage(AIUseNoticeStore.defaultsKey) private var aiNoticeAcknowledged = false

    /// Ce que montre la fenêtre (chantier 2.2) : valeur de `WindowGroup(for:)`, restaurée au relancement.
    /// La coquille la tient à jour (conversation affichée) ; aperçus et tests passent une valeur constante.
    private let windowTarget: Binding<TrivaWindowTarget>

    /// Cible à restaurer, remise UNE seule fois à la première coquille de la fenêtre (voir `WindowRestoration`).
    @State private var restoration: WindowRestoration

    /// Pas de valeur par défaut pour `stores` : seul `TrivaApp` crée les
    /// instances de l'app, les aperçus passent `TrivaSharedStores.preview()`.
    init(
        stores: TrivaSharedStores,
        windowTarget: Binding<TrivaWindowTarget> = .constant(TrivaWindowTarget.freshSearch())
    ) {
        self.stores = stores
        self.windowTarget = windowTarget
        _restoration = State(initialValue: WindowRestoration(initial: windowTarget.wrappedValue))
    }

    var body: some View {
        root
            // Tous les liens web de la fenêtre s'ouvrent dans le navigateur intégré (mission C3).
            .opensLinksInApp()
            // Mac : cette fenêtre ouvre les recherches demandées par le Service, le Dock ou la barre des menus.
            .opensExternalSearchWindows()
            // Posé AUTOUR de la coquille, hors de son `.id(selected)` : la
            // présentation survit à la reconstruction qu'un nouveau moteur
            // déclenche, au lieu d'être arrachée avec l'ancienne identité.
            .engineChangePresentation(isPresented: $isChoosingEngine) {
                engineChangeScreen
            }
            // Copie des clés de l'ancien trousseau Mac vers le trousseau protégé, hors du fil
            // principal et une seule fois par lancement (`KeychainMigration`).
            .task { await KeychainMigration.runOnce() }
            // Schéma `triva://` (touchers du widget et de l'activité en direct, chantier 2.1). Posé autour des trois
            // états de la racine : une URL reçue pendant l'onboarding entre dans la file et attend la coquille.
            // Seules `triva://new` et `triva://conversation/<UUID>` sont acceptées ; rien n'est jamais envoyé.
            .onOpenURL { SystemRouteCenter.shared.open(url: $0) }
            // Toucher un résultat Spotlight (chantier 2.1) : le système lance d'ordinaire `OpenConversationIntent` ;
            // cette activité est le chemin de secours. Entrée externe : seul un identifiant de conversation est
            // accepté, la route ne fait que naviguer.
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                guard let route = SpotlightActivityRoute.route(
                    forUserInfo: activity.userInfo,
                    identifierKey: CSSearchableItemActivityIdentifier
                ) else { return }
                SystemRouteCenter.shared.submit(route)
            }
            // Handoff (chantier 2.3) : la question en cours d'un autre appareil du même compte iCloud arrive dans la barre
            // de saisie, avec sa discussion entière (enregistrée comme conversation locale, puis ouverte) quand les flux
            // de continuation la livrent. Entrée externe, jamais envoyée.
            .continuesHandoff(store: stores.chatHistory)
            .acceptsExternalEventsInOpenWindows()
    }

    @ViewBuilder
    private var root: some View {
        if !aiNoticeAcknowledged {
            onboardingStack {
                AIUseNoticeView { aiNoticeAcknowledged = true }
            }
        } else if let selected = stores.engineSettings.selectedOption {
            TrivaRootShell(
                engine: selected,
                onChangeEngine: { isChoosingEngine = true },
                onCloseEngineChange: { isChoosingEngine = false },
                stores: stores,
                windowTarget: windowTarget,
                restoration: restoration
            )
            // Identité liée au moteur : un changement de moteur — depuis
            // l'écran de choix, les Réglages de n'importe quelle fenêtre ou la
            // fenêtre Réglages macOS — reconstruit tout le shell, donc une
            // `SearchSession` neuve liée au nouveau moteur. INDISPENSABLE au
            // bug 10 : la session fige son moteur à la construction (badge et
            // envoi en dérivent), seule une nouvelle identité peut la remplacer.
            // Démonter l'ancien `ChatView` annule aussi une génération encore en
            // vol, qui ne continue donc pas sous le badge du nouveau moteur.
            // Conséquence validée par Ben le 2026-10-04 : la conversation
            // repart à zéro. Nouveau depuis le store partagé (signalé dans le
            // rapport I4a) : cela vaut pour TOUTES les fenêtres ouvertes, le
            // moteur étant désormais commun à l'app.
            .id(selected)
        } else {
            firstLaunch
        }
    }

    /// Premier lancement, en deux étapes sans « Annuler » (il n'y a rien vers quoi revenir) :
    /// choix du moteur, puis proposition facultative d'une clé de recherche. Le moteur choisi n'est
    /// ÉCRIT dans le store qu'à la fin de la seconde étape : l'écrire à « Continuer » ferait
    /// basculer tout de suite sur la coquille et couperait l'étape en deux.
    @ViewBuilder
    private var firstLaunch: some View {
        if let engine = pendingEngine {
            onboardingStack {
                SearchKeyOnboardingView {
                    stores.engineSettings.selectedOption = engine
                }
            }
        } else {
            onboardingStack {
                AIEngineSelectionView(currentSelection: nil, onCancel: nil) { chosen in
                    pendingEngine = chosen
                }
            }
        }
    }

    /// Pile de navigation sans titre autour des écrans plein écran de l'onboarding, sur iPhone et
    /// iPad : elle réserve la place des commandes de fenêtre de l'iPad en fenêtre, qui touchaient
    /// sinon le logo (finding Q3 n°27, HIG windows.md : « Make sure window controls don't overlap
    /// toolbar items »). Inutile sur Mac, dont la fenêtre a sa propre barre de titre.
    @ViewBuilder
    private func onboardingStack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        #if os(iOS)
        NavigationStack {
            content()
                .navigationBarTitleDisplayMode(.inline)
        }
        #else
        content()
        #endif
    }

    /// Écran de choix d'un changement de moteur. Reconfirmer le moteur en
    /// vigueur ne touche pas au store : rien n'est reconstruit, la
    /// conversation continue (même règle que `SettingsView.applyPendingEngine`).
    private static let engineChangeTitle = String(
        localized: "Changer de moteur",
        comment: "Change de moteur d'IA (Apple Intelligence, modèle local ou clé API) en cours de conversation. Trois usages : info-bulle et libellé VoiceOver du bouton, titre de l'écran de choix, titre de la feuille de choix. « Moteur » = moteur d'IA."
    )

    private var engineChangeScreen: some View {
        NavigationStack {
            AIEngineSelectionView(
                currentSelection: stores.engineSettings.selectedOption,
                onCancel: { isChoosingEngine = false }
            ) { chosen in
                isChoosingEngine = false
                guard chosen != stores.engineSettings.selectedOption else { return }
                stores.engineSettings.selectedOption = chosen
            }
            .navigationTitle(Self.engineChangeTitle)
            .macSheetTitleBar(Self.engineChangeTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }
}

private extension View {
    /// Mac : un widget, un résultat Spotlight ou un raccourci qui arrive pendant qu'une fenêtre est ouverte est traité par
    /// cette fenêtre (les routes passent toutes par `SystemRouteCenter`, d'où qu'elles arrivent). Sans cela, SwiftUI crée
    /// une scène de plus pour l'événement, donc une fenêtre vide en plus de celle que la route demande (R2-04).
    /// `preferring` vide : aucune fenêtre n'est prioritaire ; `allowing: ["*"]` : toutes peuvent le prendre.
    /// Aucune fenêtre ouverte : la doc (`Scene.handlesExternalEvents(matching:)`) prend la PREMIÈRE déclaration de scène sans
    /// ce modificateur, c'est-à-dire le `WindowGroup` « Triva » (déclaré avant « Navigateur » dans `TrivaApp`) : aucun
    /// modificateur de scène n'est ajouté. `"*"` est l'usage courant pour « tout événement » (non détaillé par la doc).
    @ViewBuilder
    func acceptsExternalEventsInOpenWindows() -> some View {
        #if os(macOS)
        handlesExternalEvents(preferring: [], allowing: ["*"])
        #else
        self
        #endif
    }

    /// Plein écran sur iPhone et iPad, comme l'écran de choix du premier
    /// lancement ; feuille sur Mac, qui n'a pas de présentation plein écran.
    /// Taille plancher sur Mac : une feuille y prend sinon la taille idéale de
    /// son contenu, minuscule autour d'une `ScrollView` (même valeur que les
    /// feuilles des Réglages).
    @ViewBuilder
    func engineChangePresentation<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(macOS)
        sheet(isPresented: isPresented) {
            content()
                .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 640)
        }
        #else
        fullScreenCover(isPresented: isPresented, content: content)
        #endif
    }
}

/// Coquille à 5 destinations, une fois le moteur IA choisi.
///
/// C'est ici que vit le `TrivaRootCoordinator` de la fenêtre, et avec lui la
/// `SearchSession` (conversation en cours, provider MLX préparé,
/// `FailoverManager`), le modèle de Découvrir et la destination affichée : au-
/// dessus du contenu de la destination, qui lui est démonté à chaque
/// changement d'onglet en présentation `sidebar`. Voir le commentaire de tête
/// de `SearchSession` et celui du coordinateur.
///
/// Le moteur n'est PAS stocké ici en plus de la session : toutes les
/// destinations lisent `session.engine`, l'unique valeur dont dérivent le badge
/// et l'envoi (bug 10). Une seconde copie pourrait un jour diverger de la
/// première.
private struct TrivaRootShell: View {
    let onChangeEngine: () -> Void
    /// Ferme l'écran de choix du moteur de la fenêtre : une route du système ne doit pas s'appliquer dessous (R2-11).
    let onCloseEngineChange: @MainActor () -> Void
    let stores: TrivaSharedStores
    /// Valeur de la fenêtre (`WindowGroup(for:)`) et cible de restauration à consommer, voir `TrivaRootView`.
    let windowTarget: Binding<TrivaWindowTarget>
    let restoration: WindowRestoration

    /// Un seul état pour toute la coquille : destination, session et
    /// Découvrir changent ENSEMBLE lors d'une action entre espaces (ouvrir
    /// une conversation, « Chercher dans Triva »), ils appartiennent donc au
    /// même objet. La destination n'y est pas optionnelle : il y a toujours
    /// quelque chose à l'écran, la sidebar ne doit jamais se retrouver sans
    /// détail (voir `sidebarSelection` pour le pont vers la sélection
    /// optionnelle qu'attend `List`). Elle est AU-DESSUS du choix onglets /
    /// sidebar : une bascule de classe de taille (Split View, Stage Manager,
    /// iPhone Duo déplié) garde la destination, la conversation et le
    /// brouillon.
    @State private var coordinator: TrivaRootCoordinator

    /// Poignée sur la fenêtre système de cette coquille : sert à la ramener devant quand une autre fenêtre ouvre
    /// la conversation qu'elle tient (mission F3).
    @State private var focusHandle = WindowFocusHandle()

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Plusieurs fenêtres possibles : vrai sur Mac et sur iPad (clé multi-scènes), faux sur iPhone, où
    /// aucune entrée « nouvelle fenêtre » ne doit apparaître.
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    /// Cette fenêtre est-elle active ? Seule une fenêtre active prend une route du système (chantier 2.1).
    @Environment(\.scenePhase) private var scenePhase
    /// Vrai une fois la cible de la fenêtre restaurée : une route du système ne s'applique pas avant (sinon la
    /// restauration pourrait la recouvrir).
    @State private var didAdoptWindowTarget = false
    /// Questions venues de l'extérieur (Service, barre des menus) : voir `receiveExternalQuery`.
    @Environment(\.externalQueryInbox) private var externalQueryInbox

    /// Charnière imposée par l'extérieur (les aperçus du Duo déplié forcent `\.trivaHasHinge`). Sur appareil, la
    /// valeur est faux ici : c'est `observesDeviceHinge` qui renseigne le coordinateur.
    #if DEBUG
    @Environment(\.trivaHasHinge) private var inheritedHasHinge
    #endif

    #if DEBUG
    /// Journal de vérification (mission I1), compilé seulement en DEBUG : plier ou déplier l'iPhone Duo garde-t-il
    /// la MÊME scène (donc le même coordinateur) ? Si `apparue` reparaît avec un autre identifiant de
    /// coordinateur, la scène a été recréée et l'état de la fenêtre perdu : il faudrait `@SceneStorage`.
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Triva", category: "TrivaRootShell")
    #endif

    /// `engine` ne sert qu'à construire le coordinateur (et sa session).
    /// `State(initialValue:)` ne retient que le PREMIER pour une identité
    /// donnée — les suivants, construits à chaque réévaluation du parent, ne
    /// coûtent rien (init sans effet de bord) : c'est le `.id(selected)` posé
    /// par `TrivaRootView` qui garantit qu'un autre moteur produit une autre
    /// identité, donc une autre session.
    init(
        engine: AIEngineOption,
        onChangeEngine: @escaping () -> Void,
        onCloseEngineChange: @escaping @MainActor () -> Void,
        stores: TrivaSharedStores,
        windowTarget: Binding<TrivaWindowTarget>,
        restoration: WindowRestoration
    ) {
        self.onChangeEngine = onChangeEngine
        self.onCloseEngineChange = onCloseEngineChange
        self.stores = stores
        self.windowTarget = windowTarget
        self.restoration = restoration
        _coordinator = State(initialValue: TrivaRootCoordinator(engine: engine, stores: stores))
    }

    var body: some View {
        Group {
            switch TrivaRootNavigationStyle.preferred(for: horizontalSizeClass) {
            case .tabs:
                tabs
            case .sidebar:
                splitView
            }
        }
        // Charnière (iPhone Duo) : posée AUTOUR du choix onglets / sidebar, comme le reste, pour continuer de
        // jouer quand la classe de taille bascule. Les écrans la lisent par `\.trivaHasHinge`.
        .observesDeviceHinge($coordinator.hasHinge)
        .environment(\.trivaHasHinge, coordinator.hasHinge)
        #if DEBUG
        // Aperçus du Duo déplié seulement : ils forcent la charnière par l'environnement (revue R1, M5).
        .onAppear { if inheritedHasHinge { coordinator.hasHinge = true } }
        #endif
        // Barre latérale masquée dès que la charnière est connue, quelle que soit la posture (plié, déplié en
        // portrait ou en paysage) : la décision ne lit ni classe de taille ni taille de fenêtre, qui arrivent
        // séparément au dépliage (constaté le 24/11, mission F4). Une seule fois ; ensuite le choix est respecté.
        .onChange(of: coordinator.hasHinge) {
            coordinator.applyInitialSidebarIfNeeded()
        }
        // Posé AUTOUR du choix onglets / sidebar, pas dans une seule branche :
        // il doit continuer de jouer quand la classe de taille bascule. Une
        // conversation supprimée dans une AUTRE fenêtre (ou par « Tout
        // effacer ») vide ici le fil qui l'affichait.
        .onChange(of: stores.chatHistory.revision) {
            coordinator.historyDidChange()
        }
        // « Une recherche = une fenêtre » (chantier 2.2) : la valeur de la fenêtre suit le fil affiché.
        .onAppear { adoptWindowTarget() }
        .onDisappear {
            coordinator.windowRegistry.remove(window: coordinator.windowID)
            HandoffWindowPlacement.shared.unregister(window: coordinator.windowID)
        }
        .onChange(of: coordinator.session.chatViewModel?.currentConversationID) {
            coordinator.syncWindowTarget()
        }
        .onChange(of: coordinator.windowTarget) { _, newTarget in
            publish(newTarget)
        }
        // Routes du système (iPhone, iPad ; vide sur Mac, où le lanceur de fenêtres s'en charge) : la fenêtre
        // active les prend, une seule les consomme.
        .onChange(of: SystemRouteCenter.shared.revision, initial: true) { consumeSystemRoutes() }
        // Les routes arrivées pendant la feuille d'accord « IA cloud » sont prises à sa fermeture (C1).
        .onChange(of: coordinator.session.chatViewModel?.pendingConsent?.id) { consumeSystemRoutes() }
        .onChange(of: scenePhase) {
            consumeSystemRoutes()
        }
        .environment(\.presentationDismissal, coordinator.presentationDismissal)
        // Valeur de scène arrivée APRÈS le premier rendu (relancement : fenêtres restaurées vides, mission F3).
        .onChange(of: windowTarget.wrappedValue) { _, newValue in
            receiveLateWindowValue(newValue)
        }
        .anchorsWindowFocus(focusHandle)
        .environment(\.openConversationInNewWindow, newWindowAction)
        // Lue par `CitationView` (chat et favoris) : liens de sites déjà autorisés, ouverts sans confirmation.
        .environment(\.trustedSites, stores.trustedSites)
        // La barre de menus (`TrivaCommands`) agit sur la fenêtre au premier plan : elle lit ce coordinateur.
        .focusedSceneValue(coordinator)
        // Handoff (chantier 2.3) : la question en cours de cette fenêtre, proposée aux autres appareils si le réglage est allumé.
        .background { HandoffAdvertiser(session: coordinator.session, isForeground: { [focusHandle] in focusHandle.isForeground }) }
        // Glisser-déposer sur toute la fenêtre : fichiers, texte, adresses (chantier 2.2, M5).
        .acceptsSearchDrops(on: coordinator)
        #if DEBUG
        .onAppear {
            Self.logger.debug("Coquille apparue, coordinateur \(ObjectIdentifier(coordinator).hashValue, privacy: .public)")
        }
        #endif
        #if DEBUG
        .onChange(of: horizontalSizeClass) { _, newValue in
            Self.logger.debug("Classe de largeur : \(String(describing: newValue), privacy: .public), coordinateur \(ObjectIdentifier(coordinator).hashValue, privacy: .public)")
        }
        #endif
    }

    // MARK: Fenêtres (chantier 2.2)

    /// Première apparition : restaure la cible mémorisée (une seule fois par fenêtre), puis écrit dans la
    /// valeur de la fenêtre ce que celle-ci affiche vraiment. Une coquille reconstruite par un changement de
    /// moteur ne reçoit plus de cible : elle repart à zéro et la valeur de la fenêtre le dit.
    ///
    /// Une valeur de scène « recherche neuve » à la première apparition n'est PAS réécrite : elle peut n'être que
    /// la valeur par défaut, et la valeur restaurée du relancement (une conversation) peut encore arriver ;
    /// l'écraser la ferait perdre pour de bon (`receiveLateWindowValue`). À l'inverse, si la valeur de scène est DÉJÀ
    /// la conversation restaurée alors que la cible lue à la création de la vue était la recherche neuve par défaut,
    /// la conversation de la scène l'emporte (`WindowRestoration.take(sceneValue:)`, constat du 25/11).
    private func adoptWindowTarget() {
        coordinator.windowRegistry.setFocusAction({ [focusHandle] in focusHandle.bringToFront() }, in: coordinator.windowID)
        registerHandoffPlacement()
        coordinator.dismissShellPresentations = onCloseEngineChange
        let initial = restoration.take(sceneValue: windowTarget.wrappedValue)
        if let initial {
            coordinator.restoreWindowTarget(initial, externalInbox: externalQueryInbox)
        } else {
            coordinator.syncWindowTarget()
        }
        restoration.noteHeld(coordinator.windowTarget)
        coordinator.receiveExternalQuery(from: externalQueryInbox)
        coordinator.startDictationIfRequested(from: externalQueryInbox)
        #if DEBUG
        Self.restorationLogger.debug("Première apparition : cible lue \(initial.map(Self.describe) ?? "aucune", privacy: .public), valeur de scène \(Self.describe(windowTarget.wrappedValue), privacy: .public), cible prise \(Self.describe(coordinator.windowTarget), privacy: .public)")
        #endif
        defer {
            didAdoptWindowTarget = true
            consumeSystemRoutes()
        }
        if initial != nil, case .newSearch = coordinator.windowTarget, case .newSearch = windowTarget.wrappedValue { return }
        publish(coordinator.windowTarget)
    }

    /// Mac, Handoff (chantier 2.3) : dit au registre si cette fenêtre est devant et vide, et comment lui faire appliquer les
    /// routes d'une discussion reçue. Sur iPhone et iPad, la file des routes du système suffit : rien à enregistrer.
    private func registerHandoffPlacement() {
        #if os(macOS)
        let coordinator = coordinator
        let focusHandle = focusHandle
        HandoffWindowPlacement.shared.register(
            window: coordinator.windowID,
            isForeground: { focusHandle.isForeground },
            isEmpty: { coordinator.isEmptyForHandoff },
            apply: { routes in
                for route in routes {
                    coordinator.apply(route, canUseOtherWindows: true) { id in
                        coordinator.windowRegistry.focusHolder(of: id, excluding: nil)
                    }
                }
            },
            bringToFront: { focusHandle.bringToFront() }
        )
        #endif
    }

    /// Prend les routes du système en attente (chantier 2.1) : seulement quand cette fenêtre est active et sa cible
    /// restaurée. `drain()` ne rend chaque route qu'une fois, donc deux fenêtres iPad ne l'appliquent jamais deux fois.
    private func consumeSystemRoutes() {
        guard didAdoptWindowTarget, scenePhase == .active else { return }
        coordinator.consumeSystemRoutes(canUseOtherWindows: supportsMultipleWindows) { id in
            openWindow(id: TrivaWindowTarget.sceneID, value: TrivaWindowTarget.conversation(id))
        }
    }

    /// La valeur de scène a changé : si c'est la conversation restaurée qui arrive après coup, la fenêtre vierge la
    /// rouvre ; ce que la fenêtre a publiée elle-même (écho) est ignoré. Voir `WindowRestoration`.
    private func receiveLateWindowValue(_ value: TrivaWindowTarget) {
        let taken = coordinator.receiveLateWindowValue(value, restoration: restoration)
        #if DEBUG
        Self.restorationLogger.debug("Valeur de scène changée : \(Self.describe(value), privacy: .public), prise pour une restauration : \(taken, privacy: .public)")
        #endif
        if taken { publish(coordinator.windowTarget) }
    }

    /// N'écrit que si la valeur change : chaque écriture est enregistrée par SwiftUI pour la restauration.
    private func publish(_ target: TrivaWindowTarget) {
        restoration.noteHeld(target)
        guard windowTarget.wrappedValue != target else { return }
        windowTarget.wrappedValue = target
    }

    #if DEBUG
    /// Journal de vérification du relancement (mission F3) : `log stream --predicate 'category == "WindowRestoration"'`.
    /// Identifiants seulement, jamais de texte de question.
    private static let restorationLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Triva", category: "WindowRestoration")

    private static func describe(_ target: TrivaWindowTarget) -> String {
        switch target {
        case .newSearch(let id): "recherche neuve \(id.uuidString.prefix(8))"
        case .conversation(let id): "conversation \(id.uuidString.prefix(8))"
        }
    }
    #endif

    /// `nil` sur iPhone : l'entrée de menu n'existe alors pas.
    private var newWindowAction: OpenConversationInNewWindowAction? {
        guard supportsMultipleWindows else { return nil }
        return OpenConversationInNewWindowAction(owner: coordinator) { [coordinator] id in
            // Déjà tenue par une fenêtre (affichée ou écrite en arrière-plan) : celle-ci passe devant.
            if coordinator.windowRegistry.focusHolder(of: id, excluding: nil) { return }
            openWindow(id: TrivaWindowTarget.sceneID, value: TrivaWindowTarget.conversation(id))
        }
    }

    /// Bibliothèque et favoris : une conversation déjà affichée dans une autre fenêtre est ramenée au
    /// premier plan au lieu d'être chargée une seconde fois.
    private func openFromHistory(_ id: UUID) {
        coordinator.openConversationFromHistory(id: id, canUseOtherWindows: supportsMultipleWindows) { id in
            openWindow(id: TrivaWindowTarget.sceneID, value: TrivaWindowTarget.conversation(id))
        }
    }

    /// iPhone (et fenêtre étroite) : barre d'onglets. Les 5 destinations
    /// tiennent exactement dans les 5 emplacements d'une `TabView` iOS, donc
    /// "Réglages" y est un onglet plutôt qu'un bouton de barre d'outils : un
    /// bouton devrait être dupliqué sur chacun des 4 autres écrans (ou n'être
    /// accessible que depuis un seul, ce qui le rendrait introuvable), et le
    /// même modèle se traduit tel quel en item de sidebar sur iPad/Mac.
    private var tabs: some View {
        TabView(selection: $coordinator.selection) {
            ForEach(TrivaRootDestination.allCases) { destination in
                Tab(value: destination) {
                    content(for: destination)
                } label: {
                    Label(destination.title, systemImage: destination.systemImage)
                }
                // Identifiant stable : sur iPhone Duo plié, les onglets passent sur le côté SANS
                // libellé, et les tests UI ne peuvent plus les retrouver par leur titre.
                .accessibilityIdentifier("tab.\(destination.rawValue)")
            }
        }
    }

    /// iPad en `regular` et macOS : sidebar + détail.
    ///
    /// UNE SEULE `NavigationSplitView`, quelle que soit la charnière (revue R1, C4) : changer d'arbre quand
    /// `hasHinge` bascule remontait tout le détail (ChatView, FavoritesView…) au lancement du Duo déplié. La
    /// visibilité est donc toujours liée au coordinateur, qui la démarre à `.all` (barre latérale visible, comme
    /// l'iPad en portrait sans liaison) ; seul le Duo déplié en paysage la masque, une fois
    /// (`applyInitialSidebarIfNeeded`). Un `.automatic` lié masquait la barre latérale de l'iPad en portrait
    /// (constaté par la mission I2), d'où `.all`.
    private var splitView: some View {
        NavigationSplitView(columnVisibility: $coordinator.columnVisibility) {
            sidebar
        } detail: {
            splitDetail
        }
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            ForEach(TrivaRootDestination.allCases) { destination in
                Label(destination.title, systemImage: destination.systemImage)
                    .tag(destination)
            }
        }
        .navigationTitle(Text(verbatim: "Triva"))
    }

    /// Chaque espace a sa pile, mais toutes partagent cette colonne : leurs chemins doivent
    /// être du même type, `NavigationPath`. Quitter un écran poussé compare l'ancien chemin au
    /// nouveau, et deux types différents font planter SwiftUI sur un `try!`
    /// (`AnyNavigationPath.Error.comparisonTypeMismatch`, constaté sur iPad, QA Q1 ; un
    /// `.id` sur ce détail n'y change rien).
    private var splitDetail: some View {
        content(for: coordinator.selection)
    }

    /// `List` travaille avec une sélection optionnelle (elle peut être vidée,
    /// p. ex. en cliquant dans le vide de la sidebar sur macOS), alors que la
    /// coquille affiche toujours une destination. Ce pont ignore donc la
    /// désélection au lieu de laisser un détail vide apparaître.
    private var sidebarSelection: Binding<TrivaRootDestination?> {
        Binding(
            get: { self.coordinator.selection },
            set: { newValue in
                guard let newValue else { return }
                self.coordinator.selection = newValue
            }
        )
    }

    /// Les écrans reçoivent les INSTANCES UNIQUES de l'app (jamais leurs
    /// valeurs par défaut, qui créeraient un store de plus à chaque
    /// réévaluation de ce `body`), et leurs actions vers un autre espace
    /// passent toutes par le coordinateur (voir son commentaire de tête).
    @ViewBuilder
    private func content(for destination: TrivaRootDestination) -> some View {
        switch destination {
        case .search:
            // Pile de navigation propre à la Recherche, comme chaque autre
            // espace a la sienne (Découvrir, Réglages…) : sans elle, la barre
            // d'outils du chat (« Nouvelle conversation ») resterait invisible
            // dans la barre d'onglets iPhone, qui n'a pas de barre de
            // navigation. Titre en ligne, comme Découvrir : un grand titre
            // pousserait le badge et le fil vers le bas pour répéter le nom de
            // l'onglet.
            NavigationStack {
                EngineStatusView(
                    onChangeEngine: onChangeEngine,
                    onOpenSettings: { coordinator.showSettings() },
                    session: coordinator.session
                )
                // Mac et iPad : titre de la fenêtre = conversation affichée. iPhone : « Recherche », comme avant.
                .navigationTitle(supportsMultipleWindows ? coordinator.searchTitle : destination.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                // Lue par `ChatView`, sous `EngineStatusView`, qui n'a pas à
                // la connaître (voir `EnvironmentValues.openSearchKeySettings`).
                .environment(\.openSearchKeySettings, OpenSearchKeySettingsAction(owner: coordinator) {
                    coordinator.showSearchKeys()
                })
            }
        case .discover:
            // UN modèle par fenêtre (celui du coordinateur), chargé à travers
            // la liste d'instances effective de l'app.
            DiscoverView(model: coordinator.discover, onSearch: { coordinator.search($0) })
        case .library:
            LibraryView(
                store: stores.chatHistory,
                onOpenConversation: { openFromHistory($0) },
                onConversationDeleted: { coordinator.conversationWasDeleted(id: $0) },
                focusSearchRequest: $coordinator.isHistorySearchRequested
            )
        case .favorites:
            FavoritesView(
                store: stores.favorites,
                historyStore: stores.chatHistory,
                onOpenConversation: { openFromHistory($0) },
                navigationPath: $coordinator.favoritesPath,
                selection: $coordinator.favoritesSelection
            )
        case .settings:
            // Moteur de la SESSION (celui du badge de la Recherche) et stores
            // partagés : sans eux, la section « Moteur IA » restait masquée et
            // chaque visite des Réglages travaillait sur des stores jetables,
            // invisibles du reste de l'app. Un nouveau moteur choisi ici est
            // écrit dans le store partagé : `TrivaRootView` reconstruit alors
            // la coquille de chaque fenêtre (voir son `.id(selected)`).
            SettingsView(
                selectedEngine: coordinator.session.engine,
                onSelectEngine: { stores.engineSettings.selectedOption = $0 },
                mlxSelectionStore: stores.mlxSelection,
                cloudSelectionStore: stores.cloudSelection,
                customProviderStore: stores.customProviders,
                cloudConsentStore: stores.cloudConsent,
                instanceStore: stores.searchInstances,
                localDataEraser: stores.makeLocalDataEraser(
                    beforeErase: { [coordinator] in
                        await coordinator.session.chatViewModel?.stopAndWait()
                    },
                    attachmentVaultRoot: AttachmentFileVault.defaultRootDirectory,
                    systemIntegrations: SystemIntegrations.shared,
                    cookieStorage: .shared
                ),
                navigationPath: $coordinator.settingsPath,
                presentedSheet: $coordinator.settingsSheet,
                pendingEngine: $coordinator.settingsPendingEngine
            )
        }
    }
}

#Preview("Premier lancement") {
    TrivaRootView(stores: .preview())
}

#Preview("Moteur choisi — Apple Intelligence") {
    TrivaRootView(stores: .preview(engine: .appleIntelligence))
}

// MARK: - Aperçus du Duo déplié (mission I2)

// Ces aperçus prouvent la MISE EN PAGE à la taille de l'écran intérieur (951 x 669 en paysage, 669 x 951 en
// portrait) avec la charnière et les classes de taille forcées par l'environnement. Ils ne prouvent ni
// l'adaptation au pli, ni les barres posées sur le côté par le système, ni l'appel réel de `onHingeChange`.

#Preview("Duo déplié — paysage (951 x 669)", traits: .fixedLayout(width: 951, height: 669)) {
    TrivaRootView(stores: .preview(engine: .appleIntelligence))
        .environment(\.trivaHasHinge, true)
        .environment(\.horizontalSizeClass, .regular)
        .environment(\.verticalSizeClass, .regular)
}

#Preview("Duo déplié — portrait (669 x 951)", traits: .fixedLayout(width: 669, height: 951)) {
    TrivaRootView(stores: .preview(engine: .appleIntelligence))
        .environment(\.trivaHasHinge, true)
        .environment(\.horizontalSizeClass, .regular)
        .environment(\.verticalSizeClass, .regular)
}
