//
//  WebSearchChain.swift
//  Triva
//
//  Created by ben podrojsky on 03/11/2026.
//

import Foundation
import OSLog

/// Chaîne de repli de la recherche web (mission RI1b, décision de Ben du 2026-10-08) : la boucle
/// que `WebSearchProviding` et `OpenSourceSearchChain` annonçaient « branchée à l'intégration ».
/// Sans elle, Triva n'interrogeait que les instances SearXNG publiques, dont la plupart bloquent
/// désormais les clients sans JavaScript : une question restait souvent sans AUCUNE source.
///
/// ORDRE D'ESSAI (le même pour les trois catégories, seule la dernière maille en dépend) :
/// 1. clés de recherche personnelles, Brave, Tavily puis Linkup (`BYOKSearchSource.preferenceOrder`) ;
/// 2. SearXNG, sur le `FailoverManager` de la session (instances classées par fiabilité) ;
/// 3. recherche web du fournisseur IA cloud ACTIF — présente seulement quand le moteur de la
///    session est le cloud et qu'une clé existe (`assemble`), puisque chaque appel est payant ;
/// 4. sources ouvertes sans clé, dans l'ordre de `OpenSourceSearchChain.kinds(for:)`.
///
/// On passe à la source suivante sur ERREUR comme sur ZÉRO résultat : une instance SearXNG dont
/// les moteurs sont bloqués répond « 200, aucun résultat », et une clé épuisée lève `.rateLimited` ;
/// dans les deux cas, la source suivante a ses chances.
///
/// HORS SUJET (mission A2, décision 6 de Ben) : une réponse non vide ne suffit plus. Avant de la
/// retenir, la chaîne vérifie qu'un de ses résultats reprend les mots de la question
/// (`LexicalRelevance`, mots vides français et anglais retirés) ; sinon, source suivante. Mesuré
/// avant (rapports T1 et Q1, éval A2) : la chaîne s'arrêtait sur « Monty Python » pour une liste
/// chaînée Python, ou sur des thèses OpenAlex sans rapport, et la réponse partait de là. Aucun
/// seuil sur les scores de similarité, exprès : ils mesurent la langue autant que le sens (limite
/// documentée dans `SourceRanker`). Si AUCUNE source ne passe, la moins éloignée sort quand même
/// (le plus de mots repris ; à égalité, la première dans l'ordre d'essai), et la chaîne le dit
/// (`WebSearchChainReport.matchesQuestion`) : le rédacteur en est prévenu, la bulle le signale.
///
/// ACADÉMIQUE ET DISCUSSION : l'étape SearXNG force les moteurs (`arxiv`, `google scholar`,
/// `pubmed` ; `reddit`) puis, si la réponse est VIDE ou HORS SUJET (mission A2, décision 5),
/// relance la recherche web générale sur SearXNG : c'est le repli du bug 5, déplacé dans la
/// chaîne quand elle est branchée (`SearXNGWithWebFallbackStep`). Le placer DANS l'étape SearXNG, plutôt qu'en relançant toute la
/// chaîne en général à la fin, fait passer la recherche générale, gratuite, AVANT la recherche
/// cloud, payante, et n'use pas deux fois le quota d'une clé personnelle. Brave, Tavily, Linkup et le
/// cloud ignorent la catégorie (moteurs généralistes) ; les sources ouvertes ont leur ordre propre.
///
/// LANGUE : `language == nil` (le cas de l'app) ne convient pas à toutes les sources. Wikipédia
/// retombe alors sur `en.wikipedia.org` et Brave sur son défaut anglais ; or la chaîne s'arrête à
/// la première réponse NON VIDE, et le Wikipédia anglais répond à une question française par du
/// hors-sujet non vide (mesuré le 2026-11-04 : « Quelle est la hauteur de la tour Eiffel ? » donne
/// « List of Quebec films », contre « Tour Eiffel » sur `fr`) : cette page deviendrait la source
/// citée. Quand l'appelant n'impose pas de langue, on détecte donc celle du texte envoyé (la
/// reformulation, c'est lui que la source compare à son index) ; sous le seuil de confiance (noms
/// propres, mots isolés : « Marie Curie », « Tour Eiffel »), on prend `fallbackLanguage`, la langue
/// de l'appareil. Reçoivent cette langue : les clés personnelles et les sources ouvertes.
/// Gardent les options de l'appelant (`usesDetectedLanguage`) :
/// - SearXNG : parité avec le chemin sans chaîne (langue laissée à l'instance). Y imposer la
///   langue retirerait les sources de l'autre langue du classement, arbitrage réservé à Ben ;
/// - le cloud : Perplexity traduit la langue en `search_language_filter`, un filtre STRICT et non
///   un indice, sur l'étape payante.
///
/// RÉSULTAT : la réponse ET la source qui l'a fournie (`WebSearchChainResult.source`), pour dire
/// honnêtement à l'utilisateur d'où viennent les sources affichées, plus ce que la chaîne a
/// constaté en route (`WebSearchChainResult.report`, mission A2) : les sources laissées de côté
/// avant la retenue, et si la réponse reprend les mots de la question.
/// - Toutes les sources ont LEVÉ : `WebSearchChainError.allSourcesFailed`, un motif par source.
///   Rien n'a marché, l'utilisateur doit le savoir : le chat affiche alors une invitation à
///   ajouter une clé de recherche (`SearchKeyInvitation`), sauf si l'appareil est hors ligne
///   (`WebSearchChainError.isDeviceOffline`).
/// - Au moins une a RÉPONDU, rien de retenu : la moins éloignée (voir « HORS SUJET ») ; toutes à
///   vide, la dernière qui a répondu. Ce n'est pas un échec, la question n'a simplement aucun
///   résultat ; le prompt de rédaction le dit déjà (« Aucune source disponible. »).
/// - Une source de secours a répondu après SearXNG : le chat invite aussi, discrètement, à ajouter
///   une clé (décision 7 de Ben, `SearchKeyInvitation.init(afterFallback:retainedSource:)`).
///
/// SECONDE PASSE (mission E2d, `retryingTransientFailures`) : toutes les sources ont levé, l'appareil
/// n'est pas hors ligne. Un échec isolé d'une source ouverte (connexion perdue, DNS, délai, 5xx)
/// est souvent passager ; sans seconde chance, UNE requête manquée de Wikipédia et de Marginalia
/// donnait « Aucune source ne répond » à quelqu'un sans clé. Après un court délai, seules les
/// sources OUVERTES en échec transitoire (`.timeout`, `.unavailable`) sont réessayées, UNE fois,
/// avec la même requête et les mêmes en-têtes : jamais les clés personnelles ni la recherche cloud
/// (payantes, quota), jamais SearXNG (déjà long), jamais après un 429 (insister aggraverait), et
/// aucune protection anti-robot n'est contournée.
///
/// MODE FIABLE (`requiringTrustedDomains`, décision de Ben) : une réponse ne suffit à arrêter la
/// chaîne que si l'un de ses résultats passe le filtre de `SourceRanker`, qui reste le seul à
/// filtrer ensuite — et, depuis la mission A2, si ce résultat fiable est aussi sur le sujet :
/// « Syntaxe JavaScript » (Wikipédia, fiable) n'arrête plus une question JavaScript contre TypeScript
/// qu'elle ne traite pas (rapport T2). Sinon, une première source sans domaine fiable donnait « Aucune source fiable »
/// sans avoir essayé Wikipédia, pourtant fiable. L'ordre ne change pas, mais les sources du début
/// répondent rarement avec un domaine fiable : les clés et l'étape cloud PAYANTE sont donc plus
/// souvent sollicitées qu'hors de ce mode. Si rien ne passe, une réponse sort quand même : la
/// moins éloignée (voir « HORS SUJET »). Sans domaine fiable, le classement la vide, et le chat
/// affiche `.noReliableSources` ; fiable mais hors sujet (`matchesQuestion` faux), c'est le même état,
/// décidé AVANT la génération (`SearchArtifacts.hasOnlyOffTopicWebSources`, mission E2a, décision de
/// Ben du 2026-11-12) : le rédacteur n'est plus sollicité en Fiable. Hors Fiable, il est toujours
/// prévenu (`PromptTemplates.offTopicReminder`).
///
/// ANNULATION : vérifiée avant CHAQUE source, donc avant la recherche cloud payante, et une
/// erreur d'annulation n'est jamais comptée comme un échec de source (même critère que
/// l'orchestrateur, `SearchOrchestrator.isCancellation`). Sinon l'appui sur Stop ferait passer à
/// la source suivante, parfois payante, au lieu d'arrêter.
///
/// SECRETS : ni clé ni question de l'utilisateur dans le journal, seulement la source et le motif
/// (cas de `WebSearchError`, à messages fixes). Les providers ne lèvent que des `WebSearchError`
/// (contrat de `WebSearchProviding`) ; une autre erreur vaut `.unavailable`, jamais son texte.
///
/// CONCURRENCE : `nonisolated` + `@concurrent` sur `search`, règle du projet pour l'orchestration ;
/// chaque provider porte déjà son propre `@concurrent` pour le réseau et le décodage.
nonisolated struct WebSearchChain: Sendable {
    /// Résultats demandés à chaque source. 50 : au-delà d'une page SearXNG ordinaire (une dizaine
    /// de résultats par moteur actif, fusionnés), donc pas de troncature en pratique. C'est la
    /// parité avec le chemin historique, qui donnait la page ENTIÈRE à `SourceRanker` : un vivier
    /// tronqué à 10 (défaut de `WebSearchOptions`) ferait choisir les sources parmi 2 à 3 fois
    /// moins de candidats, et le mode Fiable, qui filtre les domaines AVANT le score, répondrait
    /// bien plus souvent « Aucune source fiable ». Chaque source borne elle-même (Brave, Tavily, Linkup,
    /// Wikipédia, Perplexity : 20 ; arXiv : 50 ; OpenAlex, Marginalia : 100) : jamais de requête
    /// refusée pour un plafond trop haut.
    static let maxResultsPerSource = 50

    /// Journal de la chaîne et de son assemblage (`WebSearchChain+Assembly.swift`) : source et
    /// motif seulement, jamais de clé ni de question.
    static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Triva",
        category: "WebSearchChain"
    )

    private let keyedProviders: [any WebSearchProviding]
    private let searxng: (any WebSearchProviding)?
    private let cloudProvider: (any WebSearchProviding)?
    private let openSourceProviders: @Sendable (WebSearchCategory) -> [any WebSearchProviding]
    private let unreadableKeySources: [WebSearchSourceKind]
    private let languageIdentifier: any TextLanguageIdentifying
    private let fallbackLanguage: String?
    private var requiresTrustedDomains = false
    /// Délai avant la seconde passe sur les sources ouvertes (voir « SECONDE PASSE »), `nil` : pas de
    /// seconde passe (défaut des tests ; l'app l'active dans `assemble`).
    private var transientRetryDelay: Duration?

    /// - Parameters:
    ///   - keyedProviders: sources à clé personnelle, dans l'ordre de préférence.
    ///   - searxng: SearXNG sur le `FailoverManager` de la session, enveloppé ici dans l'étape à
    ///     repli web (académique, discussion). `nil` : étape absente.
    ///   - cloudProvider: recherche du fournisseur IA cloud actif, `nil` hors moteur cloud.
    ///   - openSourceProviders: sources ouvertes à essayer pour une catégorie, dans l'ordre.
    ///   - unreadableKeySources: sources dont la clé n'a pas pu être lue dans le trousseau
    ///     (`assemble`). Jamais interrogées, mais comptées comme échecs `.keychainUnreadable` :
    ///     un trousseau illisible ne doit ni bloquer la recherche ni disparaître en silence.
    ///   - languageIdentifier: détection de la langue de la question (voir « LANGUE »).
    ///   - fallbackLanguage: langue à utiliser quand la détection ne tranche pas, `nil` : aucune.
    init(
        keyedProviders: [any WebSearchProviding] = [],
        searxng: (any WebSearchProviding)?,
        cloudProvider: (any WebSearchProviding)? = nil,
        openSourceProviders: @escaping @Sendable (WebSearchCategory) -> [any WebSearchProviding],
        unreadableKeySources: [WebSearchSourceKind] = [],
        languageIdentifier: any TextLanguageIdentifying = QuestionLanguageIdentifier(),
        fallbackLanguage: String? = nil
    ) {
        self.keyedProviders = keyedProviders
        self.searxng = searxng
        self.cloudProvider = cloudProvider
        self.openSourceProviders = openSourceProviders
        self.unreadableKeySources = unreadableKeySources
        self.languageIdentifier = languageIdentifier
        self.fallbackLanguage = fallbackLanguage
    }

    /// Même chaîne, sources ouvertes fournies par `OpenSourceSearchChain` (forme de l'app).
    init(
        keyedProviders: [any WebSearchProviding] = [],
        searxng: (any WebSearchProviding)?,
        cloudProvider: (any WebSearchProviding)? = nil,
        openSources: OpenSourceSearchChain = OpenSourceSearchChain(),
        unreadableKeySources: [WebSearchSourceKind] = [],
        languageIdentifier: any TextLanguageIdentifying = QuestionLanguageIdentifier(),
        fallbackLanguage: String? = nil
    ) {
        self.init(
            keyedProviders: keyedProviders,
            searxng: searxng,
            cloudProvider: cloudProvider,
            openSourceProviders: { openSources.providers(for: $0) },
            unreadableKeySources: unreadableKeySources,
            languageIdentifier: languageIdentifier,
            fallbackLanguage: fallbackLanguage
        )
    }

    /// Même chaîne, pour le mode de réponse de l'envoi (voir « MODE FIABLE ») : l'orchestrateur connaît
    /// le mode, `WebSearchChain.assemble` non.
    func requiringTrustedDomains(_ required: Bool) -> WebSearchChain {
        var copy = self
        copy.requiresTrustedDomains = required
        return copy
    }

    /// Même chaîne, avec une seconde passe sur les sources ouvertes en échec transitoire (voir
    /// « SECONDE PASSE ») après `delay`. Opt-in : l'assemblage de l'app l'active, les tests choisissent.
    func retryingTransientFailures(after delay: Duration) -> WebSearchChain {
        var copy = self
        copy.transientRetryDelay = delay
        return copy
    }

    /// Sources à essayer, dans l'ordre, pour une catégorie.
    func providers(for category: WebSearchCategory) -> [any WebSearchProviding] {
        let searxngStep: [any WebSearchProviding] = searxng.map { [SearXNGWithWebFallbackStep(base: $0)] } ?? []
        // Jamais de recherche Gemini ici : `CloudWebSearchService` ne la connaît pas (Google impose d'afficher
        // ses « Search Suggestions » avec sa recherche intégrée), donc `cloudProvider` est nil avec une clé Gemini.
        let cloudStep: [any WebSearchProviding] = cloudProvider.map { [$0] } ?? []
        return keyedProviders + searxngStep + cloudStep + openSourceProviders(category)
    }

    /// Ordre d'essai pour une catégorie, sans aucune requête (tests, futur affichage).
    func kinds(for category: WebSearchCategory) -> [WebSearchSourceKind] {
        providers(for: category).map { $0.kind }
    }

    /// Essaie les sources dans l'ordre jusqu'à la première réponse RETENUE : un de ses résultats
    /// reprend les mots de la question (voir « HORS SUJET ») et, en mode Fiable, ce résultat est sur
    /// un domaine fiable. Rien de retenu : la moins éloignée des réponses reçues (`SetAsideAnswer`).
    ///
    /// Lève `WebSearchChainError.allSourcesFailed` si toutes ont levé, `CancellationError` si la
    /// tâche est annulée ; jamais d'autre erreur.
    @concurrent
    func search(query: String, options: WebSearchOptions) async throws -> WebSearchChainResult {
        let unreadable = unreadableKeySources.map { WebSearchSourceFailure(source: $0, reason: .keychainUnreadable) }
        do {
            return try await attempt(providers(for: options.category), startingWith: unreadable, query: query, options: options)
        } catch let error as WebSearchChainError {
            guard let retry = secondPass(after: error, category: options.category) else { throw error }
            Self.logger.info("Recherche web : aucune réponse, nouvel essai des sources ouvertes en échec transitoire")
            try await Task.sleep(for: retry.delay)
            return try await retried(retry, query: query, options: options)
        }
    }

    /// Une passe sur `providers`, dans l'ordre (voir `search`). `startingWith` : échecs déjà constatés
    /// avant la passe (clés illisibles).
    @concurrent
    private func attempt(
        _ providers: [any WebSearchProviding],
        startingWith: [WebSearchSourceFailure],
        query: String,
        options: WebSearchOptions
    ) async throws -> WebSearchChainResult {
        var passedOver = startingWith
        var bestSetAside: SetAsideAnswer?
        let relevance = LexicalRelevance(query: query)
        let localized = localizedOptions(options, query: query)
        for provider in providers {
            try Task.checkCancellation()
            let kind = provider.kind
            do {
                let response = try await provider.search(
                    query: query,
                    options: Self.usesDetectedLanguage(kind) ? localized : options
                )
                let answer = SetAsideAnswer(response: response, source: kind, verdict: verdict(on: response, relevance: relevance))
                if answer.isRetained {
                    return WebSearchChainResult(response: response, source: kind, report: WebSearchChainReport(passedOver: passedOver))
                }
                Self.logger.info("Recherche web : \(kind.rawValue, privacy: .public) \(answer.setAsideReason, privacy: .public), source suivante")
                passedOver.append(WebSearchSourceFailure(source: kind, reason: .noUsableAnswer))
                if answer.ranksAbove(bestSetAside) { bestSetAside = answer }
            } catch {
                if SearchOrchestrator.isCancellation(error) { throw CancellationError() }
                let reason = WebSearchSourceFailure.Reason.searchFailed((error as? WebSearchError) ?? .unavailable)
                Self.logger.info(
                    "Recherche web : \(kind.rawValue, privacy: .public) en échec (\(String(describing: reason), privacy: .public)), source suivante"
                )
                passedOver.append(WebSearchSourceFailure(source: kind, reason: reason))
            }
        }
        // Aucune réponse : `passedOver` ne contient alors que des échecs (erreurs, clés illisibles).
        guard let bestSetAside else { throw WebSearchChainError.allSourcesFailed(passedOver) }
        return bestSetAside.result(passedOver: passedOver.filter { $0.source != bestSetAside.source })
    }

    /// Plan de la seconde passe (voir « SECONDE PASSE »).
    private struct SecondPass {
        let delay: Duration
        let providers: [any WebSearchProviding]
        /// Échecs de la première passe, dans l'ordre : la seconde en remplace les entrées.
        let failures: [WebSearchSourceFailure]
    }

    /// `nil` : pas de seconde passe. Sinon les sources OUVERTES dont l'échec est transitoire.
    private func secondPass(after error: WebSearchChainError, category: WebSearchCategory) -> SecondPass? {
        guard let delay = transientRetryDelay, !error.isDeviceOffline,
              case .allSourcesFailed(let failures) = error else { return nil }
        let transient = Set(failures.filter { Self.isTransient($0.reason) }.map(\.source))
        let providers = openSourceProviders(category).filter { transient.contains($0.kind) }
        return providers.isEmpty ? nil : SecondPass(delay: delay, providers: providers, failures: failures)
    }

    /// Délai dépassé ou source indisponible (réseau, 5xx, 403 des sources ouvertes) : une seconde
    /// tentative peut aboutir. Pas `.rateLimited` (insister aggraverait), `.invalidResponse` ni
    /// `.unauthorized` (la réponse ne changera pas).
    private static func isTransient(_ reason: WebSearchSourceFailure.Reason) -> Bool {
        guard case .searchFailed(let error) = reason else { return false }
        return error == .timeout || error == .unavailable
    }

    /// Seconde passe, résultat fusionné avec les échecs de la première (même ordre, même source par
    /// entrée, motif de la seconde tentative quand il y en a une).
    @concurrent
    private func retried(
        _ plan: SecondPass,
        query: String,
        options: WebSearchOptions
    ) async throws -> WebSearchChainResult {
        let second: WebSearchChainResult
        do {
            second = try await attempt(plan.providers, startingWith: [], query: query, options: options)
        } catch WebSearchChainError.allSourcesFailed(let again) {
            throw WebSearchChainError.allSourcesFailed(Self.merged(plan.failures, with: again, retained: nil))
        }
        return WebSearchChainResult(
            response: second.response,
            source: second.source,
            report: WebSearchChainReport(
                passedOver: Self.merged(plan.failures, with: second.report.passedOver, retained: second.source),
                matchesQuestion: second.report.matchesQuestion
            )
        )
    }

    private static func merged(
        _ first: [WebSearchSourceFailure],
        with second: [WebSearchSourceFailure],
        retained: WebSearchSourceKind?
    ) -> [WebSearchSourceFailure] {
        first.compactMap { failure in
            if failure.source == retained { return nil }
            return second.first { $0.source == failure.source } ?? failure
        }
    }

    /// Verdict sur une réponse : test lexical sur ses résultats, ou sur ses seuls domaines fiables en
    /// mode Fiable (voir « MODE FIABLE ») — sans domaine fiable, `.empty` : rien à retenir.
    private func verdict(on response: SearXNGSearchResponse, relevance: LexicalRelevance) -> LexicalRelevance.Verdict {
        guard requiresTrustedDomains else { return relevance.assess(response.results) }
        return relevance.assess(response.results.filter { SourceRanker.isTrustedDomain($0.url) })
    }

    /// Options avec la langue de la question (voir « LANGUE ») ; une langue imposée par
    /// l'appelant passe telle quelle.
    private func localizedOptions(_ options: WebSearchOptions, query: String) -> WebSearchOptions {
        guard options.language == nil else { return options }
        return WebSearchOptions(
            language: languageIdentifier.dominantLanguage(of: query) ?? fallbackLanguage,
            category: options.category,
            maxResults: options.maxResults
        )
    }

    /// Sources qui reçoivent la langue détectée (voir « LANGUE »). Énumération exhaustive exprès :
    /// une nouvelle source devra choisir.
    private static func usesDetectedLanguage(_ kind: WebSearchSourceKind) -> Bool {
        switch kind {
        case .braveSearch, .tavily, .linkup, .wikipedia, .openAlex, .arXiv, .marginalia: true
        case .searxng, .cloudProviderWebSearch: false
        }
    }
}

// MARK: - Résultat et erreurs

/// Réponse retenue par la chaîne, source qui l'a fournie, et constat de la chaîne (mission A2).
nonisolated struct WebSearchChainResult: Sendable, Equatable {
    let response: SearXNGSearchResponse
    let source: WebSearchSourceKind
    /// Vide sans chaîne (SearXNG seul, `WebSearchingAction.searchWeb`) : rien n'a été laissé de côté.
    let report: WebSearchChainReport

    init(response: SearXNGSearchResponse, source: WebSearchSourceKind, report: WebSearchChainReport = WebSearchChainReport()) {
        self.response = response
        self.source = source
        self.report = report
    }
}

/// Ce que la chaîne a constaté en route (mission A2), pour le dire à l'utilisateur : porté jusqu'à
/// la bulle par `SearchArtifacts.webSearchReport`. Rien de réseau dedans : des sources et des motifs.
nonisolated struct WebSearchChainReport: Sendable, Equatable {
    /// Sources essayées AVANT la retenue et laissées de côté, dans l'ordre (clés illisibles
    /// d'abord) : en échec, ou ayant répondu sans rien de retenu (`.noUsableAnswer`). Sert à
    /// l'invitation à ajouter une clé quand SearXNG n'a rien donné (`SearchKeyInvitation`).
    var passedOver: [WebSearchSourceFailure] = []
    /// Faux quand AUCUNE source n'a passé le test lexical (`LexicalRelevance`) : la réponse rendue
    /// est la moins éloignée de la question, probablement hors sujet. Vrai sinon, y compris pour une
    /// réponse vide (rien à signaler : il n'y a aucune source à montrer).
    var matchesQuestion = true
}

/// Échec d'une source de la chaîne. Ni clé, ni corps de réponse, ni URL : la source et un motif.
nonisolated struct WebSearchSourceFailure: Sendable, Equatable {
    nonisolated enum Reason: Sendable, Equatable {
        /// Source interrogée, en échec (message fixe de `WebSearchError`).
        case searchFailed(WebSearchError)
        /// Clé de la source illisible dans le trousseau : source jamais interrogée.
        case keychainUnreadable
        /// Source qui a RÉPONDU, sans rien de retenu (mission A2) : aucun résultat, aucun sur le
        /// sujet de la question, ou aucun domaine fiable en mode Fiable. Jamais dans
        /// `WebSearchChainError.allSourcesFailed`, qui suppose qu'aucune source n'a répondu.
        case noUsableAnswer
    }

    let source: WebSearchSourceKind
    let reason: Reason
}

/// Réponse reçue mais pas retenue (mission A2) : candidate au repli quand aucune source ne passe.
private nonisolated struct SetAsideAnswer {
    let response: SearXNGSearchResponse
    let source: WebSearchSourceKind
    let verdict: LexicalRelevance.Verdict

    var isRetained: Bool { verdict == .relevant }

    /// Rang parmi les réponses écartées : hors sujet, le nombre de mots repris ; vide (ou sans
    /// domaine fiable en mode Fiable), -1, toujours derrière une réponse qui a des résultats.
    private var rank: Int {
        if case .offTopic(let bestMatchCount) = verdict { return bestMatchCount }
        return -1
    }

    /// Meilleure que `other` ? À égalité, la PREMIÈRE reçue l'emporte (ordre de préférence de la
    /// chaîne), sauf entre réponses sans résultat : la DERNIÈRE, comportement d'avant la mission A2
    /// (« source = la dernière qui a répondu »), qu'attendent les tests et l'affichage de l'origine.
    func ranksAbove(_ other: SetAsideAnswer?) -> Bool {
        guard let other else { return true }
        return rank > other.rank || (rank < 0 && other.rank < 0)
    }

    /// Motif du journal, fixe : jamais de texte reçu ni de question.
    var setAsideReason: String {
        rank < 0 ? "sans résultat retenu" : "hors sujet (aucun résultat ne reprend les mots de la question)"
    }

    func result(passedOver: [WebSearchSourceFailure]) -> WebSearchChainResult {
        WebSearchChainResult(
            response: response,
            source: source,
            report: WebSearchChainReport(passedOver: passedOver, matchesQuestion: rank < 0)
        )
    }
}

/// Erreur de la chaîne de repli.
///
/// `CustomStringConvertible`, `description` = `userFacingMessage` : le bandeau passe par
/// `ChatViewModel+ErrorMessages.swift`, qui gère ce type ; `description` n'est qu'une sécurité
/// pour tout autre affichage, qui montrerait sinon `allSourcesFailed([…])`, un nom technique
/// en anglais. Le texte reste fixe : les motifs ne
/// portent rien qui vienne du réseau, mais ils n'y sont pas recopiés pour autant.
nonisolated enum WebSearchChainError: Error, Sendable, Equatable, CustomStringConvertible {
    /// Toutes les sources essayées ont levé une erreur, aucune n'a répondu (même à vide). Un
    /// motif par source, dans l'ordre : d'abord les clés illisibles, puis l'ordre d'essai.
    case allSourcesFailed([WebSearchSourceFailure])

    /// L'appareil est hors ligne : une clé de recherche n'y changerait rien (décision de Ben, pas
    /// d'invitation dans ce cas, `SearchKeyInvitation`).
    ///
    /// Une source au moins l'a constaté, et aucune n'a reçu de réponse HTTP qui prouverait le
    /// contraire (`.unauthorized`, `.rateLimited`, `.invalidResponse`). `.timeout` et `.unavailable`
    /// restent compatibles : le Wi-Fi qui tombe pendant une requête donne un délai dépassé sur cette
    /// source, puis `.noConnection` sur les suivantes. Une clé illisible n'a touché aucun réseau.
    var isDeviceOffline: Bool {
        guard case .allSourcesFailed(let failures) = self else { return false }
        let searchErrors = failures.compactMap { failure -> WebSearchError? in
            guard case .searchFailed(let error) = failure.reason else { return nil }
            return error
        }
        return searchErrors.contains(.noConnection) && searchErrors.allSatisfy { error in
            switch error {
            case .noConnection, .timeout, .unavailable, .missingKey, .unsupportedCategory: true
            case .unauthorized, .rateLimited, .invalidResponse: false
            }
        }
    }

    /// Une source au moins a reçu une RÉPONSE HTTP (clé refusée, limite de débit, format inattendu) :
    /// la connexion marche, ce sont les services qui refusent ou sont surchargés. Les délais et
    /// `.unavailable` ne prouvent rien (aussi bien un 5xx qu'un DNS qui échoue).
    var reachedAService: Bool {
        guard case .allSourcesFailed(let failures) = self else { return false }
        return failures.contains { failure in
            guard case .searchFailed(let error) = failure.reason else { return false }
            return error == .unauthorized || error == .rateLimited || error == .invalidResponse
        }
    }

    /// Hors ligne : se reconnecter. Un service a répondu : la connexion n'est pas en cause, ne
    /// pas la faire vérifier. Sinon : réessayer d'abord, la connexion ensuite (un échec passager
    /// est le cas le plus courant, la connexion n'est pas prouvée coupée).
    var userFacingMessage: String {
        if isDeviceOffline {
            return String(localized: "Pas de connexion à internet. Reconnecte-toi, puis réessaie.", comment: "Message d'erreur de recherche quand l'appareil n'a pas de connexion à Internet. Tutoiement voulu.")
        }
        if reachedAService {
            return String(localized: "Les sources de recherche sont surchargées ou indisponibles pour le moment. Réessaie dans un instant.", comment: "Message d'erreur de recherche quand les services de recherche ont répondu par une erreur ou une limite.")
        }
        return String(localized: "Aucune source de recherche n'a répondu. Réessaie dans un instant ; si ça continue, vérifie ta connexion.", comment: "Message d'erreur de recherche quand aucun service de recherche n'a répondu.")
    }

    var description: String { userFacingMessage }

    /// Une clé de recherche (ou celle du fournisseur IA) n'a pas pu être lue dans le trousseau : source jamais interrogée.
    /// Appareil verrouillé, c'est la cause à dire (« Déverrouille… »), pas « ajoute une clé » ni « ta clé ne marche pas »
    /// (mission F2, `SearchKeyInvitation`, `ChatViewModel.userFacingMessage(for:)`).
    var hasUnreadableKey: Bool {
        guard case .allSourcesFailed(let failures) = self else { return false }
        return failures.contains { $0.reason == .keychainUnreadable }
    }
}

// MARK: - Étape SearXNG

/// Étape SearXNG de la chaîne : en académique ou discussion, moteurs forcés puis, si la réponse
/// est VIDE ou HORS SUJET (mission A2, décision 5 de Ben : `LexicalRelevance`), recherche web
/// générale sur les mêmes instances (repli du bug 5, voir la documentation de `WebSearchChain`).
/// Une ERREUR, elle, ne déclenche pas ce second appel : quand toutes les instances ont échoué, les
/// réinterroger en général doublerait l'attente (jusqu'à 10 s par instance) pour le même échec, et
/// la chaîne passe directement à la source suivante. Une erreur du second appel remonte comme une
/// erreur de l'étape. Un second appel VIDE rend la réponse spécialisée : hors sujet, elle reste
/// une candidate de la chaîne quand aucune source ne passe, plutôt que rien.
private nonisolated struct SearXNGWithWebFallbackStep: WebSearchProviding {
    let base: any WebSearchProviding

    var kind: WebSearchSourceKind { base.kind }

    func search(query: String, options: WebSearchOptions) async throws -> SearXNGSearchResponse {
        let response = try await base.search(query: query, options: options)
        guard options.category != .general, LexicalRelevance(query: query).assess(response.results) != .relevant else {
            return response
        }
        try Task.checkCancellation()
        let generalOptions = WebSearchOptions(
            language: options.language,
            category: .general,
            maxResults: options.maxResults
        )
        let general = try await base.search(query: query, options: generalOptions)
        return general.results.isEmpty && !response.results.isEmpty ? response : general
    }
}
