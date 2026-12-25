//
//  ResponseLimits.swift
//  Triva
//
//  Created by ben podrojsky on 25/12/2026.
//

import Foundation

/// Réponse plus grosse que le plafond de son usage : lecture arrêtée, rien n'est rendu.
nonisolated struct ResponseTooLargeError: Error, Sendable, Equatable {}

/// Bornes d'une réponse venue d'un serveur que personne n'a choisi (instance publique, annuaire, flux, hébergeur
/// d'image). Sans elles, 1 Mo compressé devenait 1 Go en mémoire (mesuré), et un serveur qui envoie un octet de temps
/// en temps bloquait la recherche : `timeoutInterval` ne compte que l'inactivité.
///
/// Le système décompresse d'un bloc ce qu'il vient de recevoir : le pic de mémoire reste au-dessus du plafond (au pire
/// 561 Mo mesurés pour `search`, contre 2 à 3 Go), mais ce qui est rendu ne le dépasse jamais.
///
/// PAR USAGE, et jamais pour les IA cloud : une longue réponse y est normale, elles gardent
/// `URLSessionDataRequester.uncachedSession`.
nonisolated struct ResponseLimits: Sendable, Equatable {
    /// Plafond du corps DÉCOMPRESSÉ, en octets.
    let maxBytes: Int
    /// Durée totale, de l'envoi au dernier octet, en secondes.
    let maxDuration: TimeInterval
    /// Demande un corps non compressé et refuse, dès les en-têtes, celui qui l'est quand même : avec un plafond de 30 Mo,
    /// le pic atteignait encore 2 Go (mesuré). Pour les images seulement : elles sont déjà compressées, les autres
    /// usages y perdraient.
    var refusesCompression = false

    /// SearXNG et les autres sources de recherche : quelques centaines de Ko en temps normal.
    static let search = ResponseLimits(maxBytes: 5_000_000, maxDuration: 20)
    static let directory = ResponseLimits(maxBytes: SearXNGDirectoryRefresher.maxPayloadBytes, maxDuration: 60)
    static let feed = ResponseLimits(maxBytes: HTTPFeedFetcher.maximumResponseBytes, maxDuration: 30)
    /// Large : la visionneuse charge la photo d'origine.
    static let image = ResponseLimits(maxBytes: 30_000_000, maxDuration: 60, refusesCompression: true)

    /// Sans aucun cache, comme `uncachedSession`, avec la durée totale en plus.
    func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = maxDuration
        return configuration
    }
}

nonisolated extension URLSessionDataRequester {
    /// Une session par usage, créée une fois : `timeoutIntervalForResource` se règle par session.
    static let search = URLSessionDataRequester(limits: .search)
    static let directory = URLSessionDataRequester(limits: .directory)
    static let feed = URLSessionDataRequester(limits: .feed)
    static let image = URLSessionDataRequester(limits: .image)

    private init(limits: ResponseLimits) {
        self.init(urlSession: URLSession(configuration: limits.makeConfiguration()), limits: limits)
    }
}

nonisolated extension URLSession {
    private static let readChunkBytes = 65_536

    /// Comme `guardedData(for:)` (mêmes redirections contrôlées), mais lit au fil de l'eau et s'arrête dès que le corps
    /// dépasse `limits.maxBytes`. Une coupure ou une annulation est relancée, jamais rendue comme un corps incomplet.
    ///
    /// `@concurrent` : la boucle passe octet par octet, elle ne doit pas tourner sur l'acteur de l'appelant.
    @concurrent
    func boundedData(for request: URLRequest, limits: ResponseLimits) async throws -> (Data, URLResponse) {
        var request = request
        if limits.refusesCompression { request.setValue("identity", forHTTPHeaderField: "Accept-Encoding") }
        let (bytes, response) = try await guardedBytes(for: request)
        do {
            if limits.refusesCompression, response.isCompressed { throw ResponseTooLargeError() }
            var body = Data()
            var chunk: [UInt8] = []
            chunk.reserveCapacity(Self.readChunkBytes)
            for try await byte in bytes {
                chunk.append(byte)
                guard chunk.count == Self.readChunkBytes else { continue }
                try Task.checkCancellation()
                try body.append(chunk, upTo: limits.maxBytes)
                chunk.removeAll(keepingCapacity: true)
            }
            try Task.checkCancellation()
            try body.append(chunk, upTo: limits.maxBytes)
            return (body, response)
        } catch {
            bytes.task.cancel()
            throw error
        }
    }
}

private nonisolated extension URLResponse {
    var isCompressed: Bool {
        guard let encoding = (self as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Encoding") else { return false }
        return !["", "identity"].contains(encoding.trimmingCharacters(in: .whitespaces).lowercased())
    }
}

private nonisolated extension Data {
    mutating func append(_ chunk: [UInt8], upTo maxBytes: Int) throws {
        guard count + chunk.count <= maxBytes else { throw ResponseTooLargeError() }
        append(contentsOf: chunk)
    }
}
