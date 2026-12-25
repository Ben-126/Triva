//
//  URLCachePurger.swift
//  Triva
//
//  Created by ben podrojsky on 10/11/2026.
//

import Foundation

/// Remplace le cache HTTP partagé (`URLCache.shared`) par un cache nul, pour toute la vie de l'app.
///
/// POURQUOI : `URLSession.shared` et toute session `.default` écrivent GET et POST dans
/// `Library/Caches/<bundle>/Cache.db`, en-têtes et corps compris : clé API, question et réponse en clair. Les clients
/// de Triva ont leur session sans cache, mais le paquet ClaudeForFoundationModels crée la sienne (`.default`) sans
/// permettre d'en passer une autre : remplacer le cache partagé est le seul moyen simple de la couvrir.
nonisolated enum SharedURLCacheReplacement {
    /// Le cache d'origine, que plus rien ne remplit. Gardé pour effacer ce que les versions précédentes y ont laissé :
    /// le remplacer n'efface rien sur le disque. Y accéder installe le cache nul, une seule fois.
    static let legacyCache: URLCache = {
        let legacyCache = URLCache.shared
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        return legacyCache
    }()

    /// À appeler avant toute requête : une session garde le cache partagé qu'elle a trouvé à sa création.
    static func install() {
        _ = legacyCache
    }
}

/// Efface l'ancien cache HTTP partagé (voir `SharedURLCacheReplacement`), où sont restées en clair des questions
/// (`q=…`), des réponses et des clés API.
///
/// À CHAQUE lancement, sans drapeau « déjà fait » : `removeAllCachedResponses()` rend la main avant l'effacement réel
/// sur le disque (mesuré : app arrêtée juste après, tout y est encore). Un drapeau déclarerait donc faite une purge qui
/// ne l'est pas. Plus rien n'entre dans ce cache : la refaire ne coûte presque rien. Ne touche à rien d'autre que
/// `URLCache` : ni Trousseau, ni historique, ni préférences.
nonisolated struct URLCachePurger: Sendable {
    private let cache: URLCache

    init(cache: URLCache = SharedURLCacheReplacement.legacyCache) {
        self.cache = cache
    }

    /// `@concurrent` : vider une base SQLite peut prendre un moment, le fil principal ne doit pas l'attendre.
    @concurrent
    func purge() async {
        cache.removeAllCachedResponses()
    }
}
