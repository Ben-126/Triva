//
//  InAppBrowser.swift
//  Triva
//
//  Mission C3 (navigateur intégré, demande de Ben).
//

import SwiftUI
#if os(iOS)
import SafariServices
#else
import AppKit
import WebKit
#endif

/// UN point d'entrée pour tous les liens web de l'app : `.opensLinksInApp()`, posé UNE fois sur la
/// racine de chaque fenêtre (`TrivaRootView`, fenêtre Réglages du Mac).
///
/// Il remplace l'action `openURL` de l'environnement, que les feuilles et les fenêtres de
/// présentation héritent. Tout ce qui ouvre un lien — `Link`, lien Markdown d'une réponse, bouton
/// qui appelle `openURL(url)` — passe donc par lui sans changer une ligne de ces vues. Une page
/// `http(s)` s'ouvre dans le navigateur intégré ; le reste (`mailto:`…) revient au système.
///
/// - iPhone, iPad : `SFSafariViewController` (Safari intégré : bloqueurs de contenu, mots de passe,
///   mode lecture, partage) présenté au-dessus de ce qui est affiché, y compris d'une feuille déjà
///   ouverte : une feuille SwiftUI posée sur la racine ne peut pas se présenter par-dessus une
///   autre. Pas de `WKWebView` maison.
/// - Mac : `SFSafariViewController` n'existe pas. Une fenêtre `WebView` (WebKit, SwiftUI) dédiée,
///   à stockage NON persistant (aucun cookie ni historique gardé) et avec un bouton « Ouvrir dans
///   le navigateur » pour retrouver ses réglages de Safari. Une fenêtre plutôt qu'une feuille :
///   une feuille Mac ne peut pas s'ouvrir par-dessus une autre.
extension View {
    func opensLinksInApp() -> some View {
        modifier(OpensLinksInAppModifier())
    }
}

#if os(iOS)

private struct OpensLinksInAppModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.openURL, OpenURLAction { url in
            switch LinkRouting.route(for: url) {
            case .inApp:
                BrowserPresenter.present(url) ? .handled : .systemAction
            case .system:
                .systemAction
            }
        })
    }
}

/// Présente Safari au-dessus de l'écran visible. Isolé au main actor (UIKit).
enum BrowserPresenter {
    /// Faux si rien ne peut recevoir la présentation : l'appelant laisse alors faire le système.
    @discardableResult
    static func present(_ url: URL) -> Bool {
        guard let top = topViewController() else { return false }
        // Déjà dans le navigateur : ses propres liens sont gérés par lui.
        guard !(top is SFSafariViewController) else { return false }
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = false
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.dismissButtonStyle = .close
        // Explicite : sur iPad, présenter depuis une bulle (popover) sans style propre resterait
        // enfermé dans la bulle.
        controller.modalPresentationStyle = .pageSheet
        top.present(controller, animated: true)
        return true
    }

    /// Ferme Safari intégré s'il est affiché au-dessus de la scène active (une route du système doit être visible).
    static func dismissPresented() {
        guard let top = topViewController(), top is SFSafariViewController else { return }
        top.presentingViewController?.dismiss(animated: true)
    }

    /// Contrôleur le plus haut de la scène active (feuilles, plein écran et bulles comprises).
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

#else

private struct OpensLinksInAppModifier: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.environment(\.openURL, OpenURLAction { url in
            switch LinkRouting.route(for: url) {
            case .inApp:
                openWindow(value: url)
                return .handled
            case .system:
                return .systemAction
            }
        })
    }
}

/// Contenu de la fenêtre du navigateur intégré du Mac (`TrivaApp` : `WindowGroup(for: URL.self)`).
/// La fenêtre se ferme par son bouton ou ⌘W.
struct MacBrowserWindowContent: View {
    let url: URL

    /// Libellé et info-bulle du bouton qui ouvre la page dans le navigateur par défaut du Mac.
    private static let openExternallyTitle = LocalizedStringResource(
        "Ouvrir dans le navigateur",
        comment: "Bouton du navigateur intégré (Mac) : ouvre la page dans le navigateur par défaut du Mac (Safari, par exemple). Sert de libellé et d'info-bulle."
    )

    @State private var page: WebPage

    init(url: URL) {
        self.url = url
        _page = State(initialValue: WebPage(configuration: Self.makeConfiguration()))
    }

    static func makeConfiguration() -> WebPage.Configuration {
        var configuration = WebPage.Configuration()
        // Rien n'est gardé après la fermeture : ni cookies, ni historique, ni cache.
        configuration.websiteDataStore = .nonPersistent()
        // Explicite : `SharedCookieBlock` refuse les cookies de l'app, et WebKit reprendrait ce refus (mesuré) ; des
        // sites ne marcheraient plus. Ces cookies-ci restent en mémoire et partent avec la fenêtre.
        configuration.websiteDataStore.httpCookieStore.setCookiePolicy(.allow, completionHandler: nil)
        return configuration
    }

    private var displayedURL: URL {
        LinkRouting.displayedURL(committedURL: page.backForwardList.currentItem?.url, pageURL: page.url, initialURL: url)
    }

    /// Domaine réel de la page, toujours visible sous le titre : le titre, lui, c'est la page qui le choisit.
    private var domain: String { LinkRouting.displayedDomain(of: displayedURL) }

    var body: some View {
        WebView(page)
            .navigationTitle(page.title.isEmpty ? domain : page.title)
            .navigationSubtitle(Text(verbatim: domain))
            .toolbar { toolbarContent }
            .frame(minWidth: 640, minHeight: 480)
            .task { _ = page.load(URLRequest(url: url)) }
            .accessibilityIdentifier("browser.window")
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                if let item = page.backForwardList.backList.last { _ = page.load(item) }
            } label: {
                Label(
                    LocalizedStringResource("Précédent", comment: "Bouton du navigateur intégré (Mac) : revient à la page précédente de l'historique de navigation. Adjectif."),
                    systemImage: "chevron.backward"
                )
            }
            .disabled(page.backForwardList.backList.isEmpty)
            .accessibilityIdentifier("browser.back")
            Button {
                if let item = page.backForwardList.forwardList.first { _ = page.load(item) }
            } label: {
                Label(
                    LocalizedStringResource("Suivant", comment: "Bouton du navigateur intégré (Mac) : avance à la page suivante de l'historique de navigation (après un retour en arrière). Adjectif."),
                    systemImage: "chevron.forward"
                )
            }
            .disabled(page.backForwardList.forwardList.isEmpty)
            .accessibilityIdentifier("browser.forward")
        }
        ToolbarItem(placement: .primaryAction) {
            if page.isLoading {
                ProgressView().controlSize(.small)
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                NSWorkspace.shared.open(displayedURL)
            } label: {
                Label(Self.openExternallyTitle, systemImage: "safari")
            }
            .help(Self.openExternallyTitle)
            .accessibilityIdentifier("browser.openExternally")
        }
    }
}

#endif
