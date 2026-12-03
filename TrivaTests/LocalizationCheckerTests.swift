//
//  LocalizationCheckerTests.swift
//  TrivaTests
//
//  Chantier 2.6 (traduction). Tests de logique pure des vérificateurs de catalogues (espaces réservés,
//  noms propres et mots perdus, lexique), définis dans `LocalizationCatalogSupport.swift`.
//  Revue R (2026-12-03) : extrait de `LocalizationCatalogTests.swift` sans changer aucun test.
//

import Testing
import Foundation

// MARK: - Tests du vérificateur d'espaces réservés (logique pure)

@Suite("Catalogues : vérificateur d'espaces réservés")
struct PlaceholderCheckerTests {

    @Test("Mêmes espaces réservés, même ordre : aucun écart")
    func identicalPlaceholders() {
        #expect(PlaceholderChecker.problem(source: "Lecture de %lld sources", target: "Reading %lld sources") == nil)
        #expect(PlaceholderChecker.problem(source: "%@ : %@", target: "%@: %@") == nil)
    }

    @Test("Une version numérotée équivaut à la version simple")
    func positionalEqualsPlain() {
        #expect(PlaceholderChecker.problem(source: "%@ a refusé (erreur %lld)", target: "%1$@ rejected (error %2$lld)") == nil)
    }

    @Test("Les arguments peuvent changer d'ordre s'ils sont numérotés")
    func reorderedPositional() {
        #expect(PlaceholderChecker.problem(source: "%@ a lu %lld pages", target: "%2$lld pages were read by %1$@") == nil)
    }

    @Test("Des arguments qui changent d'ordre sans numéro sont refusés")
    func reorderedWithoutNumbers() {
        #expect(PlaceholderChecker.problem(source: "%@ a lu %lld pages", target: "%lld pages by %@") != nil)
    }

    @Test("Un espace réservé manquant est refusé")
    func missingPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Erreur : %@", target: "Error") != nil)
    }

    @Test("Un espace réservé en trop est refusé")
    func extraPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Erreur", target: "Error %@") != nil)
    }

    @Test("Un type d'argument différent est refusé")
    func differentKind() {
        #expect(PlaceholderChecker.problem(source: "%lld sources", target: "%@ sources") != nil)
        #expect(PlaceholderChecker.problem(source: "%@ sources", target: "%1$lld sources") != nil)
    }

    @Test("Le nombre de %% doit être conservé")
    func percentSigns() {
        #expect(PlaceholderChecker.problem(source: "%lld %%", target: "%lld%%") == nil)
        #expect(PlaceholderChecker.problem(source: "%lld %%", target: "%lld") != nil)
    }

    @Test("${applicationName} doit être conservé")
    func applicationName() {
        #expect(PlaceholderChecker.problem(source: "Demande à ${applicationName}", target: "Ask ${applicationName}") == nil)
        #expect(PlaceholderChecker.problem(source: "Demande à ${applicationName}", target: "Ask Triva") != nil)
    }

    @Test("Un mélange d'arguments numérotés et simples est refusé")
    func mixedNumbering() {
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %@") != nil)
    }

    @Test("Un numéro d'argument répété ou manquant est refusé")
    func badPositions() {
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %1$@") != nil)
        #expect(PlaceholderChecker.problem(source: "%@ et %@", target: "%1$@ and %3$@") != nil)
    }

    @Test("Un texte sans espace réservé n'en a pas besoin")
    func noPlaceholder() {
        #expect(PlaceholderChecker.problem(source: "Annuler", target: "Cancel") == nil)
        #expect(PlaceholderChecker.problem(source: "100 % sûr", target: "100% sure") == nil)
    }
}

@Suite("Catalogues : noms propres et mots perdus, vérificateur")
struct ProperNounCheckerTests {

    @Test("Une traduction fidèle n'a aucun écart")
    func faithfulTranslationIsAccepted() {
        #expect(ProperNounChecker.problems(french: "Aucun favori ne correspond à « %@ ».", translation: "No favorites match “%@”.", language: "en").isEmpty)
        #expect(ProperNounChecker.problems(french: "Sans clé, Triva cherche sur des instances SearXNG publiques.", translation: "Sin clave, Triva busca en instancias públicas de SearXNG.", language: "es").isEmpty)
    }

    @Test("Un nom propre perdu ou ajouté est signalé", arguments: [
        ("Triva cherche sur SearXNG.", "Searches on SearXNG."),
        ("Triva cherche sur SearXNG.", "Triva searches on SearXNG and Brave."),
        ("Le modèle d'Apple Intelligence", "The model"),
    ])
    func missingOrExtraName(french: String, translation: String) {
        #expect(!ProperNounChecker.problems(french: french, translation: translation, language: "en").isEmpty)
    }

    @Test("Un guillemet ouvrant perdu est signalé (cas réel : DeepL avait écrit `No favorites match %@.”`)")
    func lostOpeningQuote() {
        #expect(!ProperNounChecker.problems(french: "Aucun favori ne correspond à « %@ ».", translation: "No favorites match %@.”", language: "en").isEmpty)
        #expect(!ProperNounChecker.problems(french: "Aucun favori ne correspond à « %@ ».", translation: "Ningún favorito coincide con %@».", language: "es").isEmpty)
    }

    @Test("Des mots français restés dans la traduction sont signalés")
    func frenchLeftoverWords() {
        #expect(!ProperNounChecker.problems(french: "Réponse de Triva", translation: "Response de Triva", language: "en").isEmpty)
        #expect(!ProperNounChecker.problems(french: "Réponse de Triva", translation: "Respuesta du Triva", language: "es").isEmpty)
        #expect(ProperNounChecker.problems(french: "Réponse de Triva", translation: "Respuesta de Triva", language: "es").isEmpty)
    }
}

@Suite("Catalogues : lexique, vérificateur")
struct LexiconCheckerTests {

    @Test("Les mots du lexique sont acceptés dans les deux langues")
    func lexiconWordsAreAccepted() {
        #expect(LexiconChecker.problems(french: "Choisis un modèle dans les Réglages.", translation: "Choose a model in Settings.", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Choisis un modèle dans les Réglages.", translation: "Elige un modelo en Ajustes.", language: "es").isEmpty)
        #expect(LexiconChecker.problems(french: "Dans le Trousseau, avec ce moteur.", translation: "In the Keychain, with this engine.", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Dans le Trousseau, avec ce moteur.", translation: "En el Llavero, con este motor.", language: "es").isEmpty)
    }

    @Test("« template » et « locale » pour « modèle » sont refusés en anglais", arguments: [
        "Check the template selected in Settings.", "The selected locale is no longer available.",
    ])
    func englishFalseFriends(translation: String) {
        #expect(!LexiconChecker.problems(french: "Vérifie le modèle choisi dans les Réglages.", translation: translation, language: "en").isEmpty)
    }

    @Test("« plantilla » pour « modèle » et « configuración » pour « réglages » sont refusés en espagnol", arguments: [
        "Comprueba la plantilla elegida en Ajustes.", "Compruébala en la configuración de claves.",
    ])
    func spanishFalseFriends(translation: String) {
        let french = "Vérifie le modèle dans les réglages des clés."
        #expect(!LexiconChecker.problems(french: french, translation: translation, language: "es").isEmpty)
    }

    @Test("Un terme absent de la traduction est signalé, quelle que soit la casse")
    func missingTermIsReported() {
        #expect(!LexiconChecker.problems(french: "MODÈLE", translation: "TEMPLATE", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "MODÈLE", translation: "MODEL", language: "en").isEmpty)
        #expect(!LexiconChecker.problems(french: "Ouvrir Réglages", translation: "Abrir", language: "es").isEmpty)
    }

    @Test("« moteur de recherche » se traduit par « search engine » et « motor de búsqueda »")
    func searchEngine() {
        #expect(LexiconChecker.problems(french: "Ton moteur de recherche", translation: "Your search engine", language: "en").isEmpty)
        #expect(LexiconChecker.problems(french: "Ton moteur de recherche", translation: "Tu motor de búsqueda", language: "es").isEmpty)
    }

    @Test("Un texte sans mot du lexique n'a rien à vérifier")
    func unrelatedText() {
        #expect(LexiconChecker.problems(french: "Annuler", translation: "Cancel", language: "en").isEmpty)
    }
}

