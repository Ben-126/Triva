//
//  WebSearchProviding.swift
//  Triva
//
//  Created by ben podrojsky on 08/10/2026.
//

import Foundation

/// Contrat commun à toutes les sources de recherche web de Triva (décision de Ben du
/// 2026-10-08 : quatre sources de secours, toutes en V1, pour ne jamais dépendre des seules
/// instances SearXNG publiques, dont la plupart bloquent désormais les clients sans JavaScript).
///
/// Chaîne de repli (`WebSearchChain`, assemblée à chaque envoi par `SearchSession`) :
/// 1. clé de recherche personnelle (Brave / Tavily / Linkup) si présente ;
/// 2. SearXNG (instances testées et classées par fiabilité) ;
/// 3. recherche web intégrée du fournisseur IA cloud, si l'utilisateur en a une clé ;
/// 4. sources ouvertes sans clé (Wikipédia, OpenAlex, arXiv, Marginalia).
///
/// Les résultats réutilisent `SearXNGSearchResponse` / `SearXNGSearchResult` : c'est le type
/// que tout le pipeline (classement, prompt, citations, affichage des sources) consomme déjà,
/// une source de plus ne doit donc rien changer en aval.
nonisolated protocol WebSearchProviding: Sendable {
    /// Source utilisée, pour dire honnêtement à l'utilisateur d'où viennent les résultats.
    var kind: WebSearchSourceKind { get }

    /// Lance une recherche. Ne lève que des `WebSearchError` (messages fixes, jamais de clé
    /// ni d'URL contenant une clé). Doit respecter l'annulation de la `Task` appelante.
    func search(query: String, options: WebSearchOptions) async throws -> SearXNGSearchResponse
}

/// D'où viennent les résultats affichés.
///
/// Pas de source « API de recherche programmable » : retirée le 2026-10-28 (décision de Ben),
/// l'API est fermée aux nouveaux clients et son arrêt est annoncé pour le 2027-01-01. Aucune
/// donnée persistée ne portait ce cas (rien n'était encore branché), le retirer ne casse donc
/// aucun décodage.
nonisolated enum WebSearchSourceKind: String, Sendable, Equatable, CaseIterable, Codable {
    case braveSearch
    case tavily
    case linkup
    case searxng
    case cloudProviderWebSearch
    case wikipedia
    case openAlex
    case arXiv
    case marginalia

    /// Libellé court, en français, affichable à l'utilisateur.
    var displayName: String {
        switch self {
        case .braveSearch: "Brave Search"
        case .tavily: "Tavily"
        case .linkup: "Linkup"
        case .searxng: "SearXNG"
        case .cloudProviderWebSearch: String(localized: "Recherche du fournisseur IA", comment: "Nom de la source de recherche web proposée par le fournisseur d'IA en ligne de l'utilisateur (affiché comme origine des sources).")
        case .wikipedia: String(localized: "Wikipédia", comment: "Nom de la source Wikipédia (encyclopédie en ligne), dans la langue de l'interface.")
        case .openAlex: "OpenAlex"
        case .arXiv: "arXiv"
        case .marginalia: "Marginalia"
        }
    }
}

/// Paramètres communs, volontairement minimaux : chaque source traduit ce qu'elle sait faire.
nonisolated struct WebSearchOptions: Sendable, Equatable {
    /// Code langue BCP 47 court (« fr », « en »), `nil` = laisser la source décider.
    var language: String?
    var category: WebSearchCategory
    /// Plafond de résultats demandés (les sources peuvent en renvoyer moins).
    var maxResults: Int

    init(language: String? = nil, category: WebSearchCategory = .general, maxResults: Int = 10) {
        self.language = language
        self.category = category
        self.maxResults = maxResults
    }
}

/// Type de recherche demandé par la classification de la requête.
nonisolated enum WebSearchCategory: String, Sendable, Equatable, CaseIterable {
    case general
    case academic
    case discussion
}

/// Erreurs communes. Messages fixes en français : aucune clé, aucune URL, aucun corps de
/// réponse ne doit jamais y apparaître.
nonisolated enum WebSearchError: Error, Sendable, Equatable {
    /// Pas de clé enregistrée pour une source qui en exige une.
    case missingKey
    /// Clé refusée (401/403).
    case unauthorized
    /// Quota ou limite de débit atteint (429).
    case rateLimited
    /// Source indisponible (5xx, réseau, aucune instance utilisable).
    case unavailable
    /// L'appareil n'a pas de connexion (`URLError.indicatesNoConnection`) : aucune source n'y peut
    /// rien, et une clé non plus (`WebSearchChainError.isDeviceOffline`).
    case noConnection
    /// Réponse illisible ou format inattendu.
    case invalidResponse
    case timeout
    /// Cette source ne sait pas traiter cette catégorie (ex. arXiv pour une question générale).
    case unsupportedCategory

    var userFacingMessage: String {
        switch self {
        case .missingKey:
            String(localized: "Aucune clé de recherche n'est enregistrée pour ce service.", comment: "Erreur d'un service de recherche : aucune clé API n'est enregistrée pour lui.")
        case .unauthorized:
            String(localized: "La clé de recherche a été refusée.", comment: "Erreur d'un service de recherche : le service a refusé la clé API.")
        case .rateLimited:
            String(localized: "La limite de recherches de ce service est atteinte pour le moment.", comment: "Erreur d'un service de recherche : limite de requêtes atteinte.")
        case .unavailable:
            String(localized: "Ce service de recherche ne répond pas.", comment: "Erreur d'un service de recherche : le service ne répond pas.")
        case .noConnection:
            String(localized: "Pas de connexion à internet.", comment: "Erreur d'un service de recherche : l'appareil n'a pas de connexion à Internet.")
        case .invalidResponse:
            String(localized: "La réponse du service de recherche est illisible.", comment: "Erreur d'un service de recherche : réponse illisible ou au format inattendu.")
        case .timeout:
            String(localized: "Le service de recherche a mis trop de temps à répondre.", comment: "Erreur d'un service de recherche : délai dépassé.")
        case .unsupportedCategory:
            String(localized: "Ce service ne couvre pas ce type de recherche.", comment: "Erreur d'un service de recherche : il ne traite pas cette catégorie de recherche (ex. articles scientifiques).")
        }
    }
}
