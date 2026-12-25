//
//  MLXProvider.swift
//  Triva
//
//  Created by ben podrojsky on 27/08/2026.
//

import Foundation
import FoundationModels
import HuggingFace
import MLXFoundationModels
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

enum MLXProviderError: Error, Sendable, Equatable {
    case downloadFailed(description: String)
    case modelNotLoaded
    case generationFailed(description: String)
    /// Le Simulateur iOS/iPadOS n'expose pas de vrai GPU Metal à MLX : sans
    /// cette garde, `mlx::core::metal::Device` crashe le process entier
    /// (SIGABRT, "basic_string(const char*) detected nullptr") dès
    /// `prepare()` — avant même l'UI de téléchargement (voir le rapport de
    /// crash de la revue 0.8, thread `GPUEnum`). MLX local n'est donc
    /// testable que sur un appareil réel (voir CLAUDE.md : "Devices de test
    /// disponibles").
    case simulatorUnsupported
    /// iPhone, iPad : travail demandé alors que l'app reste en arrière-plan, où le système refuse le GPU
    /// (`LocalGPUGate`). Siri et Raccourcis passent normalement par le premier plan avant d'en arriver là.
    case unavailableInBackground
}

/// Progression de téléchargement d'un modèle MLX (0.5), exposée à l'UI.
///
/// À ne pas confondre avec `MLXFoundationModels.MLXDownloadProgress` (le
/// singleton `@Observable` interne du module, alimenté automatiquement en
/// parallèle par `MLXLanguageModel` — voir `load` dans `makeLanguageModel`) :
/// ce type-ci est le nôtre, et reste le seul contrat que connaît
/// `MLXModelSelectionCoordinator`.
struct MLXDownloadProgress: Sendable, Equatable {
    let fractionCompleted: Double
}

/// Génération de texte via un modèle MLX téléchargé et chargé en mémoire
/// (0.5), 100% sur l'appareil — porté sur `MLXLanguageModel` de
/// `mlx-swift-lm`, qui conforme MLX au protocole officiel
/// `FoundationModels.LanguageModel`. Le téléchargement, le cache Hugging Face
/// et la reprise restent gérés par `mlx-swift-lm` + `swift-huggingface` ; on
/// impose seulement l'emplacement de stockage et le Wi-Fi obligatoire via les
/// points d'extension `weightsLocation`/`load` de `MLXLanguageModel` :
///
/// - Stockage dans **Application Support** (pas Caches) : l'utilisateur a
///   choisi explicitement de garder ce modèle, le système ne doit jamais le
///   purger silencieusement sous pression disque comme il le ferait avec
///   Caches. Un sous-dossier par identifiant de modèle évite un
///   re-téléchargement au prochain lancement et prépare la gestion multi-
///   modèles prévue en 1.15 (voir espace utilisé, supprimer).
/// - Wi-Fi obligatoire pour tout le catalogue, sans seuil (respecte la limite
///   App Store de 200 Mo en cellulaire — le plus petit modèle la dépasse déjà).
///
/// `MLXLanguageModel` exige iOS/macOS 27, ce que la cible de déploiement du
/// projet garantit déjà partout (voir `IPHONEOS_DEPLOYMENT_TARGET`/
/// `MACOSX_DEPLOYMENT_TARGET` = 27.0) — plus besoin de vérifier ça à
/// l'exécution ni de protéger `MLXModelSelectionCoordinator`/
/// `AIProviderSelector` d'une contrainte `@available` inférieure.
actor MLXProvider: AIGenerating {
    /// Boîte type-effacée autour d'un `MLXLanguageModel` chargé, pour obtenir
    /// une session fraîche à chaque appel (voir `generate()` — aucune mémoire
    /// de conversation entre deux appels, comme l'ancien code et comme
    /// `AppleIntelligenceProvider.generate()`, puisque `LanguageModelSession`
    /// accumule son propre transcript si on la réutilise).
    private struct LoadedModel {
        let makeSession: @Sendable () -> LanguageModelSession
    }

    /// Non-`private` uniquement pour permettre à `MLXModelSelectionResolverTests`
    /// de vérifier que le provider résolu correspond bien à l'entrée attendue —
    /// même pattern que `CloudBYOKProvider.model`/`OpenAICompatibleProvider.model`.
    let entry: MLXModelCatalogEntry
    private var loaded: LoadedModel?
    /// Levier d'éviction du modèle *en cours de construction*, posé dès que
    /// `MLXLanguageModel` existe — donc AVANT `preload()`, pas après. Voir
    /// `cancel()` : c'est justement pendant le téléchargement que ce levier
    /// doit déjà être disponible pour avoir un effet.
    private var evictCurrent: (@Sendable () async -> Void)?
    /// Posé par `cancel()`, lu par `prepare()` juste après la reprise de
    /// `preload()` (le seul point de suspension entre les deux) : l'acteur
    /// étant réentrant, `cancel()` peut s'exécuter intégralement pendant
    /// cette suspension et effacer `loaded`/`evictCurrent` — sans ce drapeau,
    /// `prepare()` ressusciterait un état que `cancel()` vient de nettoyer.
    private var isCancelled = false
    /// Plus aucun travail envoyé au GPU hors du premier plan (mission M). Toujours ouverte sur Mac.
    nonisolated private let gate: LocalGPUGate

    /// `gate` : couture de test.
    init(entry: MLXModelCatalogEntry, gate: LocalGPUGate = .shared) {
        self.entry = entry
        self.gate = gate
    }

    /// Télécharge (si besoin, sinon réutilise le cache local) et charge le
    /// modèle en mémoire. À appeler avant `generate(prompt:)`.
    func prepare(onProgress: @Sendable @escaping (MLXDownloadProgress) -> Void = { _ in }) async throws {
        #if targetEnvironment(simulator)
        throw MLXProviderError.simulatorUnsupported
        #else
        isCancelled = false
        let model = Self.makeLanguageModel(for: entry, gate: gate, onProgress: onProgress)
        // Posé avant `preload()`, pas après : `cancel()` doit pouvoir
        // évincer ce modèle pendant que le téléchargement est en cours,
        // c'est le seul moment où ça a un effet (voir `cancel()`).
        evictCurrent = { await model.evict() }

        do {
            try await model.preload()
        } catch {
            evictCurrent = nil
            throw MLXProviderError.downloadFailed(description: String(describing: error))
        }

        // L'acteur est réentrant : `cancel()` a pu s'exécuter en entier
        // pendant la suspension sur `preload()` ci-dessus et effacer
        // `loaded`/`evictCurrent`. Ne pas ressusciter cet état ici.
        guard !isCancelled else { return }

        loaded = LoadedModel(makeSession: { LanguageModelSession(model: model) })
        #endif
    }

    func generate(prompt: String) async throws -> String {
        try await generate(prompt: prompt, onFinish: {})
    }

    /// Même réponse ; `onFinish` signale la vraie fin du travail MLX, Stop compris (voir `GenerationEndReporting`).
    func generate(prompt: String, onFinish: @escaping @Sendable () -> Void) async throws -> String {
        guard let loaded else {
            onFinish()
            throw MLXProviderError.modelNotLoaded
        }

        guard gate.isEnforced else {
            // Mac : la réponse est attendue directement, sa fin est la vraie fin.
            defer { onFinish() }
            do {
                let response = try await loaded.makeSession().respond(to: prompt)
                return response.content
            } catch {
                throw Self.mapGenerationError(error)
            }
        }

        // iPhone, iPad : par un flux, pour que l'appelant annulé reprenne la main tout de suite alors que
        // l'annulation de MLX, elle, attend le premier plan (`LocalGPUGate.whenActive`).
        var answer: String?
        for try await text in gatedStream(onFinish: onFinish, { loaded, yield in
            yield(try await loaded.makeSession().respond(to: prompt).content)
        }) {
            answer = text
        }
        try Task.checkCancellation()
        guard let answer else { throw CancellationError() }
        return answer
    }

    /// Vrai streaming token-par-token, même principe qu'
    /// `AppleIntelligenceProvider.streamGenerate(prompt:)`. `nonisolated` est
    /// nécessaire ici : `AIGenerating.streamGenerate` n'est pas `async`, donc
    /// un appelant hors de l'acteur doit pouvoir l'appeler sans `await` — la
    /// lecture de `loaded` (état isolé à l'acteur) se fait alors via un
    /// `await self.loaded` explicite à l'intérieur de la tâche, avant tout
    /// streaming réel, exactement comme le `guard let loaded` de `generate()`.
    nonisolated func streamGenerate(prompt: String) -> AsyncThrowingStream<String, Error> {
        streamGenerate(prompt: prompt, onFinish: {})
    }

    /// Même flux ; `onFinish` signale la fin de SA tâche (Stop compris), que la file du pool attend avant de passer
    /// la main (`PooledLocalGenerator`).
    nonisolated func streamGenerate(
        prompt: String,
        onFinish: @escaping @Sendable () -> Void
    ) -> AsyncThrowingStream<String, Error> {
        gatedStream(onFinish: onFinish) { loaded, yield in
            for try await snapshot in loaded.makeSession().streamResponse(to: prompt) {
                yield(snapshot.content)
            }
        }
    }

    /// Exécute une génération dans sa propre tâche, comptée par `LocalGPUGate` (travail en cours tant que MLX peut
    /// encore parler au GPU). Le flux abandonné l'annule : tout de suite si le GPU est permis (toujours sur Mac), au
    /// retour au premier plan sinon, car l'annulation de MLX envoie elle aussi un tampon.
    nonisolated private func gatedStream(
        onFinish: @escaping @Sendable () -> Void = {},
        _ body: @escaping @Sendable (LoadedModel, @Sendable (String) -> Void) async throws -> Void
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                // `onFinish` : vraie fin du travail MLX, signalée sur chaque chemin.
                guard let loaded = await self.loaded else {
                    continuation.finish(throwing: MLXProviderError.modelNotLoaded)
                    onFinish()
                    return
                }
                let work: LocalGPUWork
                do {
                    work = try await self.beginWork()
                } catch {
                    continuation.finish(throwing: error)
                    onFinish()
                    return
                }
                do {
                    try await body(loaded) { continuation.yield($0) }
                    if Task.isCancelled {
                        // Boucle finie par une annulation (le flux s'arrête sans erreur) : MLX peut encore finir son
                        // étape, la vraie fin n'est sûre qu'après la grâce.
                        work.finishAfterGrace(LocalGPUWork.cancellationGrace, then: onFinish)
                    } else {
                        // Fin normale : MLX a synchronisé le GPU en sortant (voir `completionGrace`).
                        work.finishAfterGrace(LocalGPUWork.completionGrace)
                        onFinish()
                    }
                    continuation.finish()
                } catch {
                    work.finishAfterGrace(then: onFinish)
                    continuation.finish(throwing: Self.mapGenerationError(error))
                }
            }
            continuation.onTermination = { [gate] _ in
                gate.whenActive { task.cancel() }
            }
        }
    }

    /// Attend que le système permette le GPU (toujours vrai sur Mac), puis compte la génération : voir `LocalGPUGate`.
    nonisolated private func beginWork() async throws -> LocalGPUWork {
        do {
            return try await gate.begin()
        } catch is LocalGPUGateError {
            throw MLXProviderError.unavailableInBackground
        }
    }

    /// Erreur de génération → erreur de ce provider (bug 6). Rien de plus à
    /// typer, vérifié dans les sources de `mlx-swift-lm` (MLXFoundationModels) :
    /// `MLXLanguageModel` ne lève aucune erreur de contexte ni de mémoire (seulement
    /// `unsupportedCapability` / `unsupportedGenerationGuide`, sans objet pour un
    /// prompt texte), et le protocole `LanguageModel` n'expose pas de taille de
    /// contexte : le framework ne peut pas lever `contextSizeExceeded` pour un
    /// backend tiers. Rien d'inventé donc — seule l'annulation ressort INTACTE
    /// (même raison que `AppleIntelligenceProvider.mapGenerationError`).
    /// `nonisolated` : appelée depuis l'acteur ET depuis la tâche non isolée de
    /// `streamGenerate`.
    nonisolated static func mapGenerationError(_ error: any Error) -> any Error {
        if error is CancellationError { return error }
        return MLXProviderError.generationFailed(description: String(describing: error))
    }

    /// À appeler quand l'utilisateur annule un téléchargement ou abandonne ce
    /// provider (voir `MLXModelSelectionCoordinator.cancelDownload()` /
    /// `.chooseAnotherModel()`).
    ///
    /// Évince le modèle du registre des chargements en cours de
    /// `MLXLanguageModel` — `ModelCache.load` protège son cache par
    /// `guard loadingTasks[modelID] === loadTask else { return loaded }` avant
    /// d'écrire `containers[modelID]`, et c'est justement `evict()` qui
    /// retire l'entrée de `loadingTasks`. Appelé pendant le téléchargement
    /// (le seul moment où `evictCurrent` est déjà posé, voir `prepare()`),
    /// ça garantit qu'un résultat obtenu après annulation ne sera jamais mis
    /// en cache ni réutilisé par un prochain `prepare()`.
    ///
    /// LIMITE CONNUE du module `mlx-swift-lm` (voir le commentaire de
    /// `ModelCache.remove` dans `MLXLanguageModel.swift` : "the load path is
    /// not cancellation-aware today") : ceci n'interrompt PAS le transfert
    /// réseau lui-même. Le téléchargement continue en tâche de fond jusqu'à
    /// sa fin naturelle (succès ou échec) même après annulation — seul son
    /// résultat est écarté. L'ancienne implémentation (actor-only,
    /// `HubClient`/`Downloader` directement awaited depuis la Task annulée
    /// par l'appelant) arrêtait réellement le transfert à la prochaine
    /// vérification de cancellation coopérative. C'est une régression de
    /// comportement inhérente à cette version du module, pas contournable
    /// depuis l'app — à arbitrer avec Ben.
    func cancel() async {
        isCancelled = true
        await evictCurrent?()
        evictCurrent = nil
        loaded = nil
    }

    /// Construit le `MLXLanguageModel` pour une entrée du catalogue, en
    /// réinjectant dans `weightsLocation`/`load` exactement la même politique
    /// de stockage et de réseau que l'ancienne implémentation actor-only
    /// (voir le commentaire de tête). `load` reçoit un `progressHandler`
    /// déjà branché par `MLXLanguageModel` sur son propre
    /// `MLXDownloadProgress.shared` interne : on le relaie tel quel en plus
    /// d'alimenter notre `onProgress` à nous, pour ne rien perdre côté
    /// framework tout en gardant le contrat existant avec l'UI.
    /// `nonisolated` : fabrique pure appelée depuis `prepare()`, c'est-à-dire
    /// depuis le contexte de l'`actor` `MLXProvider`. Sans ce marqueur elle
    /// hérite de `@MainActor` sous `-default-isolation=MainActor` et devient
    /// inappelable depuis l'acteur (erreur visible uniquement sur la cible
    /// macOS : sur simulateur iOS, `prepare()` court-circuite ce chemin via
    /// `#if targetEnvironment(simulator)`, MLX n'y fonctionnant pas).
    nonisolated private static func makeLanguageModel(
        for entry: MLXModelCatalogEntry,
        gate: LocalGPUGate,
        onProgress: @Sendable @escaping (MLXDownloadProgress) -> Void
    ) -> MLXLanguageModel {
        let storageDirectory = modelStorageDirectory(for: entry.id)
        let configuration = resolvedConfiguration(for: entry)

        return MLXLanguageModel(
            configuration: configuration,
            weightsLocation: { id in
                weightsDirectory(repoID: id, revision: entry.revision, storageDirectory: storageDirectory)
            },
            load: { configuration, progressHandler in
                excludeModelsFromBackup(storageDirectory: storageDirectory)
                let hub = hubDownloader(session: wifiOnlySession(), storageDirectory: storageDirectory)
                let load = GatedLoad()
                defer { load.finish() }
                let downloader: any Downloader = gate.isEnforced ? GatedDownloader(base: hub, gate: gate, load: load) : hub
                let container = try await LLMModelFactory.shared.loadContainer(
                    from: downloader,
                    using: #huggingFaceTokenizerLoader(),
                    configuration: configuration
                ) { progress in
                    onProgress(MLXDownloadProgress(fractionCompleted: progress.fractionCompleted))
                    progressHandler(progress)
                }
                // Chaque étape du modèle passe par la barrière (mission M). Le Mac garde le modèle tel quel.
                if gate.isEnforced {
                    await container.update { $0.model = GatedLanguageModel($0.model, gate: gate) }
                }
                return container
            }
        )
    }

    /// Résout la config MLX pour une entrée du catalogue : passe par le
    /// `LLMRegistry` (EOS tokens, prompt par défaut déjà connus pour ce
    /// modèle) quand `registryKey` existe, sinon une config minimale pointant
    /// directement sur `huggingFaceRepo`, comme le faisait l'ancien code.
    /// Logique pure, isolée de `makeLanguageModel` pour rester testable sans
    /// dépendre d'iOS/macOS 27 (`ModelConfiguration`/`LLMRegistry` n'ont pas
    /// cette contrainte).
    /// Dans les deux cas, le téléchargement vise le commit du catalogue (`entry.revision`), pas la branche « main ».
    nonisolated static func resolvedConfiguration(for entry: MLXModelCatalogEntry) -> ModelConfiguration {
        var configuration = entry.registryKey != nil
            ? LLMRegistry.shared.configuration(id: entry.huggingFaceRepo)
            : ModelConfiguration(id: entry.huggingFaceRepo)
        configuration.id = .id(entry.huggingFaceRepo, revision: entry.revision)
        return configuration
    }

    /// Dossier des poids d'un modèle : l'instantané du commit fixé par le catalogue. Un commit fixé n'écrit aucune
    /// référence « main » dans le cache : le chemin ne doit dépendre d'aucune.
    nonisolated static func weightsDirectory(repoID: String, revision: String, storageDirectory: URL) -> URL {
        let cache = HubCache(location: .fixed(directory: storageDirectory))
        guard let repo = Repo.ID(rawValue: repoID) else { return cache.cacheDirectory }
        let snapshot = try? cache.snapshotPath(repo: repo, kind: .model, commitHash: revision)
        return snapshot ?? cache.repoDirectory(repo: repo, kind: .model)
    }

    /// Téléchargement et cache Hugging Face d'un modèle. `session` : `wifiOnlySession()` dans l'app, doublure en test.
    nonisolated static func hubDownloader(session: URLSession, storageDirectory: URL) -> any Downloader {
        let hubClient = HubClient(session: session, cache: HubCache(location: .fixed(directory: storageDirectory)))
        return #hubDownloader(hubClient)
    }

    nonisolated static func modelStorageDirectory(for modelId: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base
            .appendingPathComponent("MLXModels", isDirectory: true)
            .appendingPathComponent(modelId, isDirectory: true)
    }

    /// `nonisolated` : appelée depuis la closure `load` du descripteur de modèle,
    /// qui s'exécute hors du main actor. Elle ne fait que fabriquer une
    /// `URLSessionConfiguration` locale — aucun état partagé, donc rien à isoler.
    /// Sans ce marqueur, le mode de langage Swift 6 rejette l'appel
    /// (« main actor-isolated static method cannot be called from outside of the actor »).
    nonisolated static func wifiOnlySession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.allowsCellularAccess = false
        return URLSession(configuration: configuration)
    }
}
