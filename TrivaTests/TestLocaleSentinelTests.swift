//
//  TestLocaleSentinelTests.swift
//  TrivaTests
//
//  Chantier 2.6 (traduction), mission L0. Les tests comparent des textes français (« Annuler »,
//  « Clés API »…) : ils doivent TOUJOURS tourner en français, quelle que soit la langue de la machine.
//  Cette suite est la sentinelle : si la langue ou la région des tests n'est plus fr/FR (commande sans
//  `-testLanguage fr -testRegion FR`, machine réglée autrement, schéma modifié), CES tests échouent avec un
//  message clair, au lieu de centaines de tests qui comparent du texte.
//

import Testing
import Foundation

@MainActor
@Suite("Tests : langue et région forcées en fr/FR")
struct TestLocaleSentinelTests {

    private static let hint = "Lancer les tests avec `-testLanguage fr -testRegion FR` (voir CLAUDE.md)."

    @Test("La langue de la locale courante est le français")
    func currentLanguageIsFrench() {
        #expect(Locale.current.language.languageCode == .french, Comment(rawValue: Self.hint))
    }

    @Test("La région de la locale courante est la France")
    func currentRegionIsFrance() {
        #expect(Locale.current.region == .france, Comment(rawValue: Self.hint))
    }

    @Test("La première langue préférée est le français")
    func firstPreferredLanguageIsFrench() {
        let first = Locale.preferredLanguages.first ?? ""
        #expect(first.hasPrefix("fr"), Comment(rawValue: "Langue reçue : \(first). \(Self.hint)"))
    }

    @Test("Le bundle de l'app choisit le français")
    func bundleChoosesFrench() {
        // La région de développement est l'anglais (repli d'une langue non gérée), mais `fr.lproj` existe : les
        // catalogues portent un français explicite (état « translated », voir `frenchSourceIsExplicit`).
        #expect(Bundle.main.preferredLocalizations.first == "fr", Comment(rawValue: Self.hint))
    }

    @Test("Un texte localisé sans traduction reste en français (clé = texte français)")
    func keyIsReturnedWhenNoTranslation() {
        let key = String(localized: "Annuler", comment: "Sentinelle de test, jamais affichée")
        #expect(key == "Annuler")
    }
}
