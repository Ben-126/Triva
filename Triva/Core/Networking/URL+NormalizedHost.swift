//
//  URL+NormalizedHost.swift
//  Triva
//
//  Lot cyber C7.
//

import Foundation

nonisolated extension URL {
    /// Hôte en minuscules, tel qu'il est écrit dans l'adresse : crochets d'une IPv6 gardés, vrai nom internationalisé en
    /// punycode (« münchen.de » → « xn--mnchen-3ya.de »). `nil` si l'adresse n'a pas d'hôte.
    ///
    /// Un « % » y RESTE : le décoder ferait passer « impots.gouv.fr%2F.evil.example » ou une lettre sosie pour le vrai
    /// site, alors que le système se connecte ailleurs (mesuré). Un hôte qui en contient n'est donc jamais fiable.
    var normalizedHost: String? {
        guard let host = URLComponents(url: absoluteURL, resolvingAgainstBaseURL: true)?.encodedHost?.lowercased(),
              !host.isEmpty else { return nil }
        return host
    }

    /// Domaine à MONTRER pour une adresse venue du web (sources, articles, images) : `normalizedHost` sans « www. ». Une
    /// lettre sosie se voit donc (« xn--pple-43d.com »), au prix d'un nom moins lisible pour les vrais sites accentués
    /// (choix de Ben, 2026-12-25). Le classement des sources garde `SourceRanker.normalizedHost(of:)`.
    static func displayedHost(of rawURL: String) -> String? {
        guard let host = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines))?.normalizedHost else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst("www.".count)) : host
    }
}
