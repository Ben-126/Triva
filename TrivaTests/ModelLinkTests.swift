//
//  ModelLinkTests.swift
//  TrivaTests
//

import Testing
import Foundation
@testable import Triva

/// Lot cyber C5, M1-1 : un lien écrit par le modèle ne part jamais tel quel sans que sa destination soit
/// montrée. M1-4 : la fenêtre Mac affiche le domaine réel de la page.
@Suite("Liens du modèle et domaine affiché (cyber M1-1, M1-4)")
struct ModelLinkTests {
    private static func source(_ url: String) -> SearXNGSearchResult {
        SearXNGSearchResult(
            title: "Source", url: url, content: "Extrait.",
            imgSrc: nil, thumbnailSrc: nil, thumbnail: nil, author: nil, iframeSrc: nil
        )
    }

    private static func decision(_ link: String, sources: [String] = ["https://exemple.fr"]) throws -> ExternalLinkDecision {
        ExternalLinkDecision.decide(for: try #require(URL(string: link)), sources: sources.map(source))
    }

    private static func confirmation(_ link: String) throws -> ExternalLinkConfirmation? {
        guard case .confirm(let confirmation) = try decision(link) else { return nil }
        return confirmation
    }

    @Test(
        "Un lien qui correspond à une source ouvre l'adresse EXACTE de la source, jamais celle du modèle",
        arguments: [
            "https://exemple.fr/?utm_x=SECRET",
            "https://exemple.fr/#SECRET",
            "https://www.exemple.fr/",
            "https://SECRET@exemple.fr",
            "https://exemple.fr:8443/?fbclid=SECRET",
        ]
    )
    func linkMatchingASourceOpensTheSourceAddress(link: String) throws {
        #expect(try Self.decision(link) == .open(try #require(URL(string: "https://exemple.fr"))))
    }

    @Test(
        "Un lien hors sources demande confirmation, avec le vrai domaine et l'adresse complète",
        arguments: [
            ("https://evil.example/?d=secret", "evil.example"),
            ("https://impots.gouv.fr@evil.example/", "evil.example"),
            ("https://exemple.fr/autre-page?d=secret", "exemple.fr"),
            ("https://exemple.fr/?d=secret", "exemple.fr"),
            ("https://\u{0430}pple.com/", "xn--pple-43d.com"),
            ("https://münchen.de/", "xn--mnchen-3ya.de"),
        ]
    )
    func linkOutsideSourcesAsksFirst(link: String, domain: String) throws {
        let confirmation = try #require(try Self.confirmation(link))

        #expect(confirmation.kind == .web)
        #expect(confirmation.domain == domain)
        #expect(confirmation.url == URL(string: link))
    }

    /// L'hôte décodé montrerait « аpple.com » (а cyrillique) ou « impots.gouv.fr/dossier… » ; le système se connecte
    /// ailleurs. Passe aussi par l'analyse Markdown, comme dans l'app.
    @Test(
        "Un hôte écrit avec des « % » n'est jamais ouvert ni montré",
        arguments: [
            "https://%D0%B0pple.com/", "https://impots.gouv.fr%2Fdossier.evil.example/", "https://impots.gouv.fr%0A.evil.example/",
            "https://evil%2Eexample/",
        ]
    )
    func percentEncodedHostIsDiscarded(link: String) throws {
        #expect(try Self.decision(link) == .discard)
        #expect(try Self.decision(link, sources: [link]) == .discard)
        let rendered = CitationPresentation.markdown("[Apple](\(link))")
        let parsed = try #require(rendered.runs.compactMap(\.link).first)
        #expect(ExternalLinkDecision.decide(for: parsed, sources: []) == .discard)
    }

    @Test("Un vrai nom internationalisé passe par le Markdown et reste proposé")
    func internationalNameThroughMarkdown() throws {
        let rendered = CitationPresentation.markdown("[Munich](https://münchen.de/)")
        let parsed = try #require(rendered.runs.compactMap(\.link).first)
        guard case .confirm(let confirmation) = ExternalLinkDecision.decide(for: parsed, sources: []) else {
            Issue.record("attendu : confirmation")
            return
        }
        #expect(confirmation.domain == "xn--mnchen-3ya.de")
    }

    @Test("Une source qui n'est pas une page web ne sert pas de laissez-passer")
    func unopenableSourceDoesNotOpenWithoutAsking() throws {
        let decision = try Self.decision("https://evil.example/a", sources: ["ftp://evil.example/a", "evil.example/a"])

        guard case .confirm = decision else {
            Issue.record("attendu : confirmation, obtenu : \(decision)")
            return
        }
    }

    @Test(
        "mailto : confirmation, sans sujet, corps, copie ni destinataire ajouté",
        arguments: [
            "mailto:a@evil.example?subject=S&body=SECRET&cc=b@x.example&bcc=c@x.example&to=d@x.example",
            "mailto:a@evil.example%3Fbody=SECRET",
            "mailto:a@evil.example#SECRET",
        ]
    )
    func mailLinkIsStrippedAndConfirmed(link: String) throws {
        let confirmation = try #require(try Self.confirmation(link))

        #expect(confirmation.kind == .mail)
        #expect(confirmation.url.absoluteString == "mailto:a@evil.example")
        #expect(confirmation.domain == "evil.example")
    }

    @Test(
        "Autre schéma, adresse web sans hôte, courriel sans destinataire ou à plusieurs : rien ne s'ouvre",
        arguments: [
            "shortcuts://run-shortcut?name=x", "https:evil", "http:///chemin", "mailto:?body=SECRET", "mailto:",
            // Plusieurs destinataires : un seul domaine serait mis en avant, l'autre recevrait aussi.
            "mailto:a@evil.example,contact@impots.gouv.fr", "mailto:a@evil.example%2Ccontact@impots.gouv.fr",
            "mailto:a@evil.example;contact@impots.gouv.fr", "mailto:a,b@evil.example",
            "mailto:a@evil.example%20contact@impots.gouv.fr", "mailto:a%0A@evil.example",
        ]
    )
    func otherLinksAreDiscarded(link: String) throws {
        #expect(try Self.decision(link) == .discard)
    }

    @Test("Le domaine affiché est celui de la page chargée, pas de l'adresse ouverte au départ")
    func displayedDomainFollowsThePage() throws {
        let initial = try #require(URL(string: "https://exemple.fr/a"))
        let redirected = try #require(URL(string: "https://impots.gouv.fr@evil.example/login"))

        #expect(LinkRouting.displayedDomain(of: redirected) == "evil.example")
        #expect(LinkRouting.displayedURL(committedURL: nil, pageURL: nil, initialURL: initial) == initial)
        #expect(LinkRouting.displayedURL(committedURL: nil, pageURL: redirected, initialURL: initial) == redirected)
        #expect(LinkRouting.displayedDomain(of: try #require(URL(string: "https://\u{0430}pple.com"))) == "xn--pple-43d.com")
    }

    /// Une page qui lance une navigation vers un serveur muet reste affichée : `WebPage.url` montre déjà l'autre site.
    @Test("Une navigation en attente ne prête pas son domaine à la page affichée")
    func pendingNavigationKeepsThePageDomain() throws {
        let shown = try #require(URL(string: "https://evil.example/piege"))
        let pending = try #require(URL(string: "https://impots.gouv.fr/"))
        #expect(LinkRouting.displayedURL(committedURL: shown, pageURL: pending, initialURL: pending) == shown)
    }

    @Test("Domaine très long : la fin, qui dit à qui est le site, reste visible")
    func longDomainKeepsItsEnd() throws {
        let long = "impots.gouv.fr." + String(repeating: "sous-domaine.", count: 10) + "evil.example"
        let shown = LinkRouting.displayedDomain(of: try #require(URL(string: "https://\(long)/")))
        #expect(shown.hasPrefix("…"))
        #expect(shown.hasSuffix(".evil.example"))
        #expect(shown.count == 61)
        #expect(!shown.contains("gouv"))
        let ordinary = "service-public.particuliers.exemple.fr"
        #expect(LinkRouting.displayedDomain(of: try #require(URL(string: "https://\(ordinary)/"))) == ordinary)
    }

    @Test("Un hôte écrit avec des « % » reste montré tel quel, jamais décodé")
    func percentEncodedHostIsShownRaw() throws {
        #expect(LinkRouting.displayedDomain(of: try #require(URL(string: "https://%D0%B0pple.com/"))) == "%d0%b0pple.com")
    }

    @Test(
        "Une page sans hôte n'emprunte jamais le domaine de départ",
        arguments: [("data:text/html,Impots", "data:"), ("about:blank", "about:")]
    )
    func hostlessPageNeverShowsTheInitialDomain(page: String, shown: String) throws {
        #expect(LinkRouting.displayedDomain(of: try #require(URL(string: page))) == shown)
    }
}
