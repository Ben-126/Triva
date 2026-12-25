//
//  SharedCookieBlock.swift
//  Triva
//
//  Lot cyber C7.
//

import Foundation

/// Plus aucun cookie dans `HTTPCookieStorage.shared`, que l'app n'utilise jamais exprès.
///
/// POURQUOI : `URLSession.shared` et toute session `.default` y gardent les cookies reçus
/// (`Library/Cookies/Cookies.binarycookies`) et les renvoient à chaque requête. Les clients de Triva ont leur session
/// éphémère, mais le paquet ClaudeForFoundationModels crée la sienne (`.default`) sans permettre d'en passer une autre.
/// Le téléchargement des modèles MLX (`MLXProvider.wifiOnlySession()`) est aussi en `.default` : la règle s'y applique.
///
/// MESURÉ (macOS 27) : `.never` sur le stockage partagé suffit à bloquer ces deux sortes de sessions, même si
/// `URLSessionConfiguration.httpCookieAcceptPolicy` dit autre chose. Les cookies DÉJÀ là partent quand même avec les
/// requêtes : il faut aussi les retirer (l'effacement est sur le disque dès le retour).
///
/// ATTENTION : cette règle est écrite sur le disque, et WebKit la reprend au lancement suivant pour SES stockages.
/// Une vue web doit demander ses cookies explicitement (`MacBrowserWindowContent.makeConfiguration()`).
nonisolated enum SharedCookieBlock {
    /// À appeler au lancement, avant toute requête. Refuse les nouveaux cookies et retire les anciens.
    static func install(on storage: HTTPCookieStorage) {
        storage.cookieAcceptPolicy = .never
        purge(storage)
    }

    static func purge(_ storage: HTTPCookieStorage) {
        storage.removeCookies(since: .distantPast)
    }
}
