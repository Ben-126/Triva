//
//  LegalLinksLocaleTests.swift
//  TrivaTests
//
//  Chantier 2.6, mission D2 : les pages légales ouvertes depuis les Réglages suivent la langue de l'app
//  (fr -> pages françaises, en -> docs/en/, es -> docs/es/, toute autre langue -> anglais).
//  Tout est testé avec une langue explicite : aucun résultat ne dépend de la machine.
//

import Foundation
import Testing
@testable import Triva

// Suite non isolée : `LegalLinks` et `LegalLanguage` sont `nonisolated`.
struct LegalLinksLocaleTests {
    private let base = URL(string: "https://exemple.test/Triva/")!

    // MARK: - Langue

    @Test(
        "La langue des pages vient de la première localisation préférée ; toute autre langue donne l'anglais",
        arguments: [
            (["fr"], LegalLanguage.french),
            (["fr-CA"], .french),
            (["en"], .english),
            (["en-GB"], .english),
            (["es"], .spanish),
            (["es-419"], .spanish),
            (["es_MX"], .spanish),
            (["de"], .english),
            (["pt-BR"], .english),
            (["zh-Hans"], .english),
            (["Base"], .english),
            ([""], .english),
            ([], .english),
            (["es", "fr"], .spanish),
            (["de", "fr"], .english),
        ]
    )
    func resolvesTheLanguage(localizations: [String], expected: LegalLanguage) {
        #expect(LegalLanguage.resolve(preferredLocalizations: localizations) == expected)
    }

    @Test("Sans paramètre, la langue est celle du bundle de l'app")
    func currentLanguageComesFromTheMainBundle() {
        #expect(LegalLanguage.current == LegalLanguage.resolve(preferredLocalizations: Bundle.main.preferredLocalizations))
    }

    // MARK: - Adresses

    @Test("Français : les pages existantes, à la racine")
    func frenchPages() {
        let expected: [LegalLinks.Page: String] = [
            .privacy: "confidentialite.html",
            .terms: "conditions.html",
            .legalNotice: "mentions-legales.html",
            .support: "assistance.html",
            .licenses: "licences.html",
        ]
        for (page, file) in expected {
            #expect(LegalLinks.url(for: page, base: base, language: .french).absoluteString == "https://exemple.test/Triva/" + file)
        }
    }

    @Test("Anglais : les fichiers réels de docs/en/")
    func englishPages() {
        let expected: [LegalLinks.Page: String] = [
            .privacy: "en/privacy.html",
            .terms: "en/terms.html",
            .legalNotice: "en/legal-notice.html",
            .support: "en/support.html",
            .licenses: "en/licenses.html",
        ]
        for (page, file) in expected {
            #expect(LegalLinks.url(for: page, base: base, language: .english).absoluteString == "https://exemple.test/Triva/" + file)
        }
    }

    @Test("Espagnol : les fichiers de docs/es/")
    func spanishPages() {
        let expected: [LegalLinks.Page: String] = [
            .privacy: "es/privacidad.html",
            .terms: "es/terminos.html",
            .legalNotice: "es/aviso-legal.html",
            .support: "es/soporte.html",
            .licenses: "es/licencias.html",
        ]
        for (page, file) in expected {
            #expect(LegalLinks.url(for: page, base: base, language: .spanish).absoluteString == "https://exemple.test/Triva/" + file)
        }
    }

    @Test("Une page, trois adresses distinctes")
    func eachLanguageHasItsOwnAddress() {
        for page in LegalLinks.Page.allCases {
            let addresses = LegalLanguage.allCases.map { LegalLinks.url(for: page, base: base, language: $0) }
            #expect(Set(addresses).count == LegalLanguage.allCases.count)
        }
    }

    @Test("Sans langue donnée, la page est celle de la langue de l'app")
    func defaultLanguageIsTheAppLanguage() {
        for page in LegalLinks.Page.allCases {
            #expect(LegalLinks.url(for: page) == LegalLinks.url(for: page, language: .current))
            #expect(LegalLinks.url(for: page, base: base) == LegalLinks.url(for: page, base: base, language: .current))
        }
    }

    @Test("Les pages de toutes les langues s'ouvrent dans le navigateur intégré")
    func everyLanguageOpensInApp() {
        for language in LegalLanguage.allCases {
            for page in LegalLinks.Page.allCases {
                #expect(LinkRouting.route(for: LegalLinks.url(for: page, language: language)) == .inApp)
            }
        }
    }

    // MARK: - Signalement

    @Test("Sans adresse de support, « Signaler » ouvre la page d'assistance de la langue demandée")
    func reportFallbackFollowsTheLanguage() {
        #expect(LegalLinks.reportDestination(supportEmail: "", base: base, language: .french).absoluteString == "https://exemple.test/Triva/assistance.html")
        #expect(LegalLinks.reportDestination(supportEmail: " ", base: base, language: .english).absoluteString == "https://exemple.test/Triva/en/support.html")
        #expect(LegalLinks.reportDestination(supportEmail: "\n", base: base, language: .spanish).absoluteString == "https://exemple.test/Triva/es/soporte.html")
    }

    @Test("Avec une adresse de support, le signalement reste un e-mail, quelle que soit la langue")
    func reportMailIsLanguageIndependent() {
        for language in LegalLanguage.allCases {
            let url = LegalLinks.reportDestination(supportEmail: "aide@exemple.test", base: base, language: language)
            #expect(url.scheme == "mailto")
            #expect(url.absoluteString.hasPrefix("mailto:aide@exemple.test"))
        }
    }

    // MARK: - Cohérence avec docs/

    /// Racine du dépôt, retrouvée depuis ce fichier (`TrivaTests/` est au premier niveau).
    private static let repositoryRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// Chaque adresse publiée doit correspondre à une page source de `docs/` (`x.html` vient de `x.md`) : un nom
    /// de fichier changé d'un côté seulement ferait un lien mort dans les Réglages.
    @Test("Chaque lien français et anglais pointe vers un fichier existant de docs/", arguments: [LegalLanguage.french, .english])
    func publishedPagesExistInDocs(language: LegalLanguage) {
        for page in LegalLinks.Page.allCases {
            let source = Self.repositoryRoot
                .appending(path: "docs")
                .appending(path: page.path(in: language).replacingOccurrences(of: ".html", with: ".md"))
            #expect(FileManager.default.fileExists(atPath: source.path), "Page absente : \(source.path)")
        }
    }

    /// `docs/es/` a été écrit par la mission D1 : le dossier doit exister (revue R, 2026-12-03 : le test ne
    /// passe plus à vide si le dossier disparaît), et tous les noms doivent y être.
    @Test("Chaque lien espagnol pointe vers un fichier existant de docs/es/")
    func spanishPagesExistInDocsOnceWritten() {
        let folder = Self.repositoryRoot.appending(path: "docs").appending(path: "es")
        #expect(FileManager.default.fileExists(atPath: folder.path), "Dossier absent : \(folder.path)")
        for page in LegalLinks.Page.allCases {
            let source = Self.repositoryRoot
                .appending(path: "docs")
                .appending(path: page.path(in: .spanish).replacingOccurrences(of: ".html", with: ".md"))
            #expect(FileManager.default.fileExists(atPath: source.path), "Page absente : \(source.path)")
        }
    }
}
