//
//  DictationLocaleResolver.swift
//  Triva
//
//  Spec 2.7 (voix), §2 et décision de Ben du 26/11 : la dictée se fait dans la langue de l'appareil
//  (première langue préférée), sans réglage.
//

import Foundation
import Speech

nonisolated struct DictationLocaleResolver: Sendable {

    /// Renvoie la langue équivalente prise en charge par la reconnaissance, ou `nil`.
    typealias Lookup = @Sendable (Locale) async -> Locale?

    let preferredLanguages: [String]
    private let lookup: Lookup

    init(preferredLanguages: [String], lookup: @escaping Lookup) {
        self.preferredLanguages = preferredLanguages
        self.lookup = lookup
    }

    /// Résolveur de l'appareil. Par défaut interroge `DictationTranscriber.supportedLocale(equivalentTo:)`.
    static func device(lookup: @escaping Lookup = { await DictationTranscriber.supportedLocale(equivalentTo: $0) }) -> DictationLocaleResolver {
        DictationLocaleResolver(preferredLanguages: Locale.preferredLanguages, lookup: lookup)
    }

    /// La première langue préférée seulement (on n'essaie pas les suivantes : c'est « la langue de
    /// l'appareil »). Sans langue préférée, la langue courante. Lance `.localeUnsupported` sinon.
    func resolve() async throws -> Locale {
        let requested = preferredLanguages.first.map { Locale(identifier: $0) } ?? Locale.current
        guard let supported = await lookup(requested) else {
            throw DictationFailure.localeUnsupported
        }
        return supported
    }
}
