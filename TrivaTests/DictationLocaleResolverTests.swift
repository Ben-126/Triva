//
//  DictationLocaleResolverTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §2 : langue de la dictée = première langue de l'appareil. Aucun appel au vrai
//  DictationTranscriber ici : son résultat dépend de la machine.
//

import Testing
import Foundation
import Synchronization
@testable import Triva

@Suite("Dictée : langue")
struct DictationLocaleResolverTests {

    private nonisolated final class Recorder: Sendable {
        private let asked = Mutex<[String]>([])
        var requests: [String] { asked.withLock { $0 } }
        func record(_ locale: Locale) { asked.withLock { $0.append(locale.identifier) } }
    }

    private func resolver(
        languages: [String],
        recorder: Recorder = Recorder(),
        supported: @escaping @Sendable (Locale) -> Locale?
    ) -> DictationLocaleResolver {
        DictationLocaleResolver(preferredLanguages: languages) { locale in
            recorder.record(locale)
            return supported(locale)
        }
    }

    @Test("La langue prise en charge par le système est celle qui est renvoyée")
    func returnsSupportedLocale() async throws {
        let resolver = resolver(languages: ["fr-FR", "en-US"]) { _ in Locale(identifier: "fr_FR") }
        let locale = try await resolver.resolve()
        #expect(locale.identifier == "fr_FR")
    }

    @Test("Seule la première langue préférée est interrogée")
    func onlyFirstLanguage() async throws {
        let recorder = Recorder()
        let resolver = resolver(languages: ["fr-CH", "en-US", "es-ES"], recorder: recorder) { $0 }
        _ = try await resolver.resolve()
        #expect(recorder.requests.count == 1)
        #expect(Locale(identifier: recorder.requests[0]).language.languageCode?.identifier == "fr")
    }

    @Test("Première langue non prise en charge : erreur, sans essayer la suivante")
    func unsupportedFirstLanguageFails() async {
        let recorder = Recorder()
        let resolver = resolver(languages: ["br-FR", "fr-FR"], recorder: recorder) { _ in nil }
        await #expect(throws: DictationFailure.localeUnsupported) {
            _ = try await resolver.resolve()
        }
        #expect(recorder.requests.count == 1)
    }

    @Test("Le système peut ramener une variante (fr devient fr_FR)")
    func equivalentLocaleIsUsed() async throws {
        let resolver = resolver(languages: ["fr"]) { _ in Locale(identifier: "fr_FR") }
        #expect(try await resolver.resolve().identifier == "fr_FR")
    }

    @Test("Sans langue préférée, on interroge la langue courante de l'appareil")
    func emptyLanguagesUsesCurrentLocale() async throws {
        let recorder = Recorder()
        let resolver = resolver(languages: [], recorder: recorder) { $0 }
        _ = try await resolver.resolve()
        #expect(recorder.requests == [Locale.current.identifier])
    }

    @Test("Le texte de l'erreur de langue est celui de la spec")
    func errorMessage() {
        #expect(DictationFailure.localeUnsupported.message == "La dictée n'est pas disponible dans la langue de ton appareil.")
    }

    @Test("Le résolveur de l'appareil lit bien Locale.preferredLanguages")
    func deviceResolverUsesPreferredLanguages() {
        let resolver = DictationLocaleResolver.device { $0 }
        #expect(resolver.preferredLanguages == Locale.preferredLanguages)
    }
}
