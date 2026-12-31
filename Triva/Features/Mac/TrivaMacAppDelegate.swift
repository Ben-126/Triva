//
//  TrivaMacAppDelegate.swift
//  Triva
//
//  Chantier 2.2 (M7) : délégué AppKit du Mac, pour ce que SwiftUI ne couvre pas (Services, menu du Dock).
//

#if os(macOS)
import AppKit
import CoreSpotlight
import os

/// Branché par `@NSApplicationDelegateAdaptor` dans `TrivaApp`. Quatre rôles seulement :
/// - installer le fournisseur de Services (`TrivaServicesProvider`) ;
/// - donner son menu au Dock (clic droit sur l'icône) : « Nouvelle recherche » ;
/// - effacer les copies temporaires de pièces jointes à la sortie de l'app (⌘Q : les fenêtres ne sont pas fermées une
///   à une, leurs coffres ne se vident donc pas d'eux-mêmes) ;
/// - relayer les activités que SwiftUI ne livre plus aux vues du Mac (macOS 27.3) : Handoff et résultat Spotlight touché.
final class TrivaMacAppDelegate: NSObject, NSApplicationDelegate {
    /// Titre de l'entrée du menu du Dock ; même libellé que Fichier > Nouvelle recherche.
    static let dockNewSearchTitle = String(localized: "Nouvelle recherche", comment: "Ouvre une barre de saisie vide pour une nouvelle recherche. Usages : menu Fichier (Mac, iPad), entrée du menu du Dock (Mac), titre d'une fenêtre sans conversation, raccourci Siri et Raccourcis. Une seule traduction pour tous.")

    private let launcher: ExternalSearchLauncher
    private let servicesProvider: TrivaServicesProvider
    private let handoff: HandoffInbound
    private let submitRoute: @MainActor (SystemRoute) -> Void
    /// Dossier des copies temporaires à effacer à la sortie ; `nil` : rien à effacer (app qui héberge les tests
    /// unitaires, dont le dossier temporaire est celui de la vraie app).
    private let attachmentVaultRoot: URL?

    init(
        launcher: ExternalSearchLauncher,
        attachmentVaultRoot: URL? = AttachmentFileVault.defaultRootDirectory,
        handoff: HandoffInbound = .shared,
        submitRoute: @escaping @MainActor (SystemRoute) -> Void = { SystemRouteCenter.shared.submit($0) }
    ) {
        self.launcher = launcher
        self.handoff = handoff
        self.submitRoute = submitRoute
        self.attachmentVaultRoot = attachmentVaultRoot
        self.servicesProvider = TrivaServicesProvider(launcher: launcher)
        super.init()
    }

    /// Initialiseur que demande `@NSApplicationDelegateAdaptor`.
    override convenience init() {
        self.init(
            launcher: .shared,
            attachmentVaultRoot: TrivaTestHost.isHostingUnitTests() ? nil : AttachmentFileVault.defaultRootDirectory
        )
    }

    /// Dès « will » et non « did » : quand le système lance Triva pour un Service, il envoie la demande aussitôt
    /// l'app prête.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = servicesProvider
    }

    /// Documents de l'utilisateur copiés dans `tmp` (Coup d'œil, glisser-déposer) : rien ne doit y survivre à la sortie.
    func applicationWillTerminate(_ notification: Notification) {
        guard let attachmentVaultRoot else { return }
        AttachmentFileVault.purgeAll(rootDirectory: attachmentVaultRoot)
    }

    // MARK: Activités (Handoff, Spotlight)

    /// L'utilisateur a touché l'icône Handoff ; le contenu n'est pas encore là. `false` : AppKit garde son indication.
    func application(_ application: NSApplication, willContinueUserActivityWithType userActivityType: String) -> Bool {
        HandoffLog.logger.notice("Receveur Mac : activité annoncée par le système (type reconnu=\(userActivityType == HandoffPayload.activityType, privacy: .public))")
        return false
    }

    /// Entrée EXTERNE : l'en-tête Handoff et l'identifiant Spotlight sont vérifiés, rien n'est jamais envoyé. Une autre
    /// activité est laissée au système.
    func application(
        _ application: NSApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        if userActivity.activityType == CSSearchableItemActionType {
            guard let route = SpotlightActivityRoute.route(
                forUserInfo: userActivity.userInfo,
                identifierKey: CSSearchableItemActivityIdentifier
            ) else { return false }
            submitRoute(route)
            return true
        }
        return handoff.receiveFromAppDelegate(userActivity)
    }

    func application(_ application: NSApplication, didFailToContinueUserActivityWithType userActivityType: String, error: any Error) {
        HandoffLog.logger.error("Receveur Mac : contenu de l'activité non obtenu (\(HandoffLog.describe(error), privacy: .public))")
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        makeDockMenu()
    }

    /// Menu du Dock, séparé du protocole pour être testé.
    func makeDockMenu() -> NSMenu {
        let menu = NSMenu()
        let item = NSMenuItem(
            title: Self.dockNewSearchTitle,
            action: #selector(newSearchFromDock),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc func newSearchFromDock() {
        launcher.requestNewSearch()
        NSApp.activate()
    }
}
#endif
