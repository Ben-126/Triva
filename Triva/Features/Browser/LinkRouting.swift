//
//  LinkRouting.swift
//  Triva
//
//  Mission C3 (navigateur intégré, demande de Ben).
//

import Foundation

/// Où va un lien. Logique pure, testable sans interface.
nonisolated enum LinkRouting {
    enum Route: Equatable, Sendable {
        /// Navigateur intégré de l'app.
        case inApp
        /// Le système décide (`mailto:`, `tel:`, schémas d'autres apps…) : reste externe.
        case system
    }

    /// Seules les pages web (`http`, `https`, avec un hôte) s'ouvrent dans l'app : le navigateur
    /// intégré refuse tout autre schéma, et un `mailto:` doit ouvrir l'app Mail.
    static func route(for url: URL) -> Route {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(percentEncoded: false), !host.isEmpty
        else { return .system }
        return .inApp
    }

    /// Au-delà, le début d'un domaine est coupé (cyber R1).
    private static let maximumDomainLength = 60

    /// Adresse de la page AFFICHÉE : `committedURL`, celle de l'historique. `pageURL` (`WebPage.url`) montre déjà
    /// l'adresse visée par une navigation qui n'a pas abouti, alors que l'ancienne page est toujours à l'écran
    /// (mesuré) : elle ne sert que tant que rien n'est chargé.
    static func displayedURL(committedURL: URL?, pageURL: URL?, initialURL: URL) -> URL {
        committedURL ?? pageURL ?? initialURL
    }

    /// Domaine à montrer pour une page (cyber M1-4). Une page sans hôte (`data:`, `about:`) n'emprunte jamais
    /// un domaine : elle montre son schéma. Un nom internationalisé sort en punycode, pour qu'un sosie ne passe
    /// pas pour l'original. Trop long, il perd son DÉBUT : la fin dit à qui est le site, et le système, lui,
    /// couperait la fin.
    static func displayedDomain(of url: URL) -> String {
        if let host = url.normalizedHost {
            return host.count > maximumDomainLength ? "…" + host.suffix(maximumDomainLength) : host
        }
        return url.scheme.map { "\($0):" } ?? ""
    }
}
