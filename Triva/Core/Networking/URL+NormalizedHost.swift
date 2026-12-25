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
}
