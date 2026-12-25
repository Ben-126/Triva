//
//  RedirectGuard.swift
//  Triva
//
//  Created by ben podrojsky on 25/12/2026.
//

import Foundation
import os

/// Redirection refusée par `RedirectGuard` : la seconde requête n'est jamais partie. Ne porte aucune adresse
/// (elle vient d'un tiers), seulement le statut 3xx reçu.
nonisolated struct RefusedRedirectError: Error, Sendable, Equatable {
    let statusCode: Int
}

/// Contrôle les redirections d'UNE requête. `URLSession` les suit toutes par défaut ; or :
/// - une page, une image, un flux ou une instance publique pouvait ainsi faire interroger la box ou un service de
///   l'appareil (ATS laisse passer `localhost` et les IP privées en http, mesuré) ;
/// - le système ne retire que `Authorization` : les clés placées dans un autre en-tête suivaient chez le nouvel hôte,
///   et le corps d'un POST aussi en 307 et 308 (mesuré).
///
/// Règle déduite de la requête de DÉPART, pour qu'aucun appelant n'ait à y penser : avec une clé, même schéma, même
/// hôte et même port ; sans clé, seul le passage du public au privé est refusé (une instance personnelle locale qui
/// redirige vers elle-même continue de marcher).
nonisolated final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    /// En-têtes de clé envoyés par Triva. En ajouter un ici ET dans `RedirectGuardTests.KeyedCall`. L'`API-Key` de
    /// Marginalia n'y est pas : sa valeur, « public », n'est pas un secret.
    static let keyHeaders = ["Authorization", "x-api-key", "x-goog-api-key", "X-Subscription-Token"]

    private let request: URLRequest
    private let refusal = OSAllocatedUnfairLock<RefusedRedirectError?>(initialState: nil)

    init(request: URLRequest) {
        self.request = request
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        if Self.allows(newRequest.url, from: response.url, for: request) {
            completionHandler(newRequest)
        } else {
            refusal.withLock { $0 = RefusedRedirectError(statusCode: response.statusCode) }
            completionHandler(nil)
        }
    }

    /// Une redirection refusée rend la réponse 3xx comme si c'était la réponse finale : l'appelant doit la distinguer
    /// d'un vrai 3xx (le 304 des flux, par exemple), d'où l'erreur.
    func throwIfRefused() throws {
        if let error = refusal.withLock({ $0 }) { throw error }
    }

    /// `source` : l'adresse qui redirige, pas celle de départ (un détour par un site public ne rouvre pas le réseau local).
    static func allows(_ target: URL?, from source: URL?, for request: URLRequest) -> Bool {
        guard let target else { return false }
        if keyHeaders.contains(where: { request.value(forHTTPHeaderField: $0) != nil }) {
            guard let origin = request.url.flatMap(origin(of:)) else { return false }
            return Self.origin(of: target) == origin
        }
        if SearXNGInstanceAddress.isPublicHost(url: target) { return true }
        // Un hôte écrit avec des « % » n'est ni public ni local : décodé, il passerait pour une instance personnelle.
        guard let host = source?.normalizedHost, !host.contains("%") else { return false }
        return SearXNGInstanceAddress.isLocalOrPrivate(host: host)
    }

    private static func origin(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host()?.lowercased() else { return nil }
        return "\(scheme)://\(host):\(url.port ?? (scheme == "https" ? 443 : 80))"
    }
}

nonisolated extension URLSession {
    /// Comme `data(for:)`, redirections contrôlées par `RedirectGuard`. Lève `RefusedRedirectError`.
    func guardedData(for request: URLRequest) async throws -> (Data, URLResponse) {
        let redirects = RedirectGuard(request: request)
        let result = try await data(for: request, delegate: redirects)
        try redirects.throwIfRefused()
        return result
    }

    /// Comme `bytes(for:)`, redirections contrôlées par `RedirectGuard`. Lève `RefusedRedirectError`.
    func guardedBytes(for request: URLRequest) async throws -> (URLSession.AsyncBytes, URLResponse) {
        let redirects = RedirectGuard(request: request)
        let result = try await bytes(for: request, delegate: redirects)
        do {
            try redirects.throwIfRefused()
        } catch {
            result.0.task.cancel()
            throw error
        }
        return result
    }
}
