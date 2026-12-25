//
//  ExternalLinkDecision.swift
//  Triva
//
//  Lot cyber C5, M1-1.
//

import Foundation

/// Lien hors sources (ou courriel) en attente de l'accord de l'utilisateur.
nonisolated struct ExternalLinkConfirmation: Equatable, Sendable, Identifiable {
    enum Kind: Sendable, Equatable { case web, mail }
    let kind: Kind
    /// Adresse ouverte si l'utilisateur accepte, montrée en entier avant.
    let url: URL
    /// Vrai domaine de destination, mis en avant.
    let domain: String
    var id: URL { url }
    /// Hôte à retenir si l'utilisateur ouvre ce lien ; `nil` : la confirmation sera redemandée à chaque fois.
    var rememberableHost: String? { kind == .web ? ExternalLinkDecision.rememberableHost(of: url) : nil }
}

/// Que faire d'un lien écrit dans une réponse. La réponse vient d'un modèle nourri de pages web : le texte
/// d'un lien ne dit rien de sa destination, et l'adresse elle-même peut emporter des données de la
/// conversation. Logique pure, testable sans interface.
nonisolated enum ExternalLinkDecision: Equatable, Sendable {
    /// Lien vers une source affichée : l'adresse EXACTE de la source, jamais celle écrite par le modèle. Ou lien vers
    /// un site déjà autorisé : l'adresse écrite, telle quelle (risque accepté par Ben le 2026-12-25 : elle peut
    /// emporter des données vers ce site).
    case open(URL)
    case confirm(ExternalLinkConfirmation)
    case discard

    /// - Parameter trustedHosts: hôtes déjà autorisés (`rememberableHost(of:)`). Vide : tout est confirmé.
    static func decide(
        for url: URL,
        sources: [SearXNGSearchResult],
        trustedHosts: Set<String> = []
    ) -> ExternalLinkDecision {
        guard CitationPresentation.isAllowedExternalLink(url) else { return .discard }
        if url.scheme?.lowercased() == "mailto" { return mailDecision(for: url) }
        // Hôte écrit avec des « % » : son nom décodé peut être un sosie, et le système se connecte ailleurs.
        guard let host = url.normalizedHost, !host.contains("%") else { return .discard }

        // La clé ignore des paramètres de suivi, le fragment, l'identifiant et le port : elle sert à
        // CHOISIR la source, jamais à laisser passer l'adresse reçue.
        let key = SourceRanker.normalizedURLKey(for: url.absoluteString)
        let sourceURL = sources.lazy
            .filter { SourceRanker.normalizedURLKey(for: $0.url) == key }
            .compactMap { CitationPresentation.openableURL(for: $0) }
            .first
        if let sourceURL { return .open(sourceURL) }
        if let host = rememberableHost(of: url), trustedHosts.contains(host) { return .open(url) }
        return .confirm(ExternalLinkConfirmation(kind: .web, url: url, domain: host))
    }

    /// Hôte EXACT à retenir quand l'utilisateur ouvre `url`, et la même règle pour s'en servir ensuite. `nil`, donc
    /// confirmation à chaque fois : autre chose que https, identifiant dans l'adresse (même vide), port non standard,
    /// hôte écrit avec des « % », adresse du réseau local (elle désigne un autre appareil sur un autre réseau) ou
    /// raccourcisseur (il mène n'importe où) : choix de Ben, 2026-12-25. Un sous-domaine ou un point final font un autre hôte.
    static func rememberableHost(of url: URL) -> String? {
        guard let components = URLComponents(url: url.absoluteURL, resolvingAgainstBaseURL: true),
              components.scheme?.lowercased() == "https",
              components.percentEncodedUser == nil, components.percentEncodedPassword == nil,
              components.port == nil || components.port == standardHTTPSPort,
              let host = url.normalizedHost,
              SearXNGInstanceAddress.isPublicHost(url: url), !isLinkShortener(host)
        else { return nil }
        return host
    }

    private static let standardHTTPSPort = 443

    /// Raccourcisseurs courants. Liste forcément incomplète : un inconnu est traité comme un site ordinaire.
    private static let linkShorteners: Set<String> = [
        "bit.ly", "bl.ink", "buff.ly", "cutt.ly", "dub.sh", "goo.gl", "is.gd", "lnkd.in", "ow.ly", "rb.gy", "rebrand.ly",
        "s.id", "short.io", "shorturl.at", "t.co", "t.ly", "tiny.cc", "tinyurl.com", "urlz.fr", "v.gd",
    ]

    private static func isLinkShortener(_ host: String) -> Bool {
        let name = host.trimmingCharacters(in: ["."])
        return linkShorteners.contains { name == $0 || name.hasSuffix("." + $0) }
    }

    /// Courriel : une seule adresse, sans sujet, corps ni destinataire ajouté. Un « ? » écrit `%3F` est
    /// coupé lui aussi.
    private static func mailDecision(for url: URL) -> ExternalLinkDecision {
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path ?? ""
        let address = String(path.prefix { $0 != "?" && $0 != "#" })
        // UN seul destinataire : d'une liste, un seul domaine serait mis en avant alors que tous reçoivent.
        guard address.filter({ $0 == "@" }).count == 1,
              !address.contains(where: { $0.isWhitespace || $0 == "," || $0 == ";" }),
              let at = address.firstIndex(of: "@"), at > address.startIndex
        else { return .discard }
        let domain = address[address.index(after: at)...]
        guard !domain.isEmpty, domain.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" })
        else { return .discard }

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        guard let cleaned = components.url else { return .discard }
        // Passage par `URL` pour le punycode d'un domaine internationalisé.
        let shownDomain = URL(string: "https://\(domain)")?.host(percentEncoded: false) ?? String(domain)
        return .confirm(ExternalLinkConfirmation(kind: .mail, url: cleaned, domain: shownDomain))
    }
}
