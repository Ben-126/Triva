//
//  MLXModelCatalogText.swift
//  Triva
//
//  Chantier 2.6 (mission RX) : textes traduisibles du catalogue des modèles MLX.
//

import Foundation

/// Les textes du catalogue (`summary`, `strengths`, `tradeoffs`) sont écrits en français dans
/// `Resources/mlx-models.json`. Xcode ne voit que les `String(localized: "…")` écrits en littéral dans le code :
/// une chaîne lue dans un JSON n'entrerait jamais dans le catalogue de chaînes. Ce fichier redit donc ces textes en
/// littéraux, rangés par identifiant de modèle, et `MLXModelCatalog.load` les met à la place de ceux du JSON.
///
/// - Le français affiché ne change pas : en français, `String(localized:)` rend la clé, c'est-à-dire le texte même
///   du JSON. Un test (`MLXModelCatalogTextTests`) compare les deux sur le vrai fichier, texte par texte.
/// - Le JSON reste la source des données (taille, score, repo…) et le repli : un modèle sans entrée ici (ajouté au
///   JSON sans toucher à ce fichier) garde ses textes français, sans planter ; le même test signale l'oubli.
/// - `displayName` (« Qwen3 4B ») est un nom de modèle : il n'est pas traduit.
enum MLXModelCatalogText {
    struct Texts: Equatable {
        let summary: String
        let strengths: [String]
        let tradeoffs: [String]
    }

    /// Les textes traduits du modèle `id`, ou `nil` si ce fichier ne le connaît pas.
    static func texts(forModelID id: String) -> Texts? {
        switch id {
        case "qwen3-0_6b-4bit": textsQwen3_0_6b()
        case "qwen3-1_7b-4bit": textsQwen3_1_7b()
        case "qwen3-4b-4bit": textsQwen3_4b()
        case "qwen3-8b-4bit": textsQwen3_8b()
        case "qwen3-14b-4bit": textsQwen3_14b()
        case "qwen3-30b-a3b-4bit": textsQwen3_30b_a3b()
        case "qwen3-32b-4bit": textsQwen3_32b()
        default: nil
        }
    }

    /// L'entrée avec ses textes dans la langue de l'app (inchangée si l'identifiant est inconnu).
    static func localized(_ entry: MLXModelCatalogEntry) -> MLXModelCatalogEntry {
        guard let texts = texts(forModelID: entry.id) else { return entry }
        return MLXModelCatalogEntry(
            id: entry.id,
            displayName: entry.displayName,
            huggingFaceRepo: entry.huggingFaceRepo,
            revision: entry.revision,
            registryKey: entry.registryKey,
            license: entry.license,
            downloadSizeBytes: entry.downloadSizeBytes,
            recommendedGPUWorkingSetBytes: entry.recommendedGPUWorkingSetBytes,
            capabilityScore: entry.capabilityScore,
            supportsThinkingMode: entry.supportsThinkingMode,
            isMixtureOfExperts: entry.isMixtureOfExperts,
            isAdvancedOnly: entry.isAdvancedOnly,
            summary: texts.summary,
            strengths: texts.strengths,
            tradeoffs: texts.tradeoffs
        )
    }

    // MARK: - Un modèle par fonction

    private static func textsQwen3_0_6b() -> Texts {
        Texts(
            summary: String(localized: "Ultra-léger et très rapide, pour les appareils les plus contraints.", comment: "Présentation du modèle d'IA local « Qwen3 0.6B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Démarre quasi instantanément", comment: "Point fort du modèle d'IA local « Qwen3 0.6B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Charge sur presque tous les appareils", comment: "Point fort du modèle d'IA local « Qwen3 0.6B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Réponses plus simples", comment: "Compromis du modèle d'IA local « Qwen3 0.6B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
                String(localized: "Moins fiable sur des questions complexes", comment: "Compromis du modèle d'IA local « Qwen3 0.6B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
            ]
        )
    }

    private static func textsQwen3_1_7b() -> Texts {
        Texts(
            summary: String(localized: "Léger et rapide, meilleure qualité que le 0.6B pour un coût mémoire encore faible.", comment: "Présentation du modèle d'IA local « Qwen3 1.7B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Bon compromis sur iPhone et Mac d'entrée de gamme", comment: "Point fort du modèle d'IA local « Qwen3 1.7B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Toujours très réactif", comment: "Point fort du modèle d'IA local « Qwen3 1.7B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Reste limité sur les questions qui demandent du raisonnement", comment: "Compromis du modèle d'IA local « Qwen3 1.7B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
            ]
        )
    }

    private static func textsQwen3_4b() -> Texts {
        Texts(
            summary: String(localized: "Net saut de qualité, adapté à un Mac 16 Go typique.", comment: "Présentation du modèle d'IA local « Qwen3 4B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Bien plus fiable que les tailles inférieures", comment: "Point fort du modèle d'IA local « Qwen3 4B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Reste fluide sur Mac standard", comment: "Point fort du modèle d'IA local « Qwen3 4B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Plus lent qu'un 0.6B/1.7B", comment: "Compromis du modèle d'IA local « Qwen3 4B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
                String(localized: "Demande un peu plus de RAM", comment: "Compromis du modèle d'IA local « Qwen3 4B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange). RAM = mémoire vive."),
            ]
        )
    }

    private static func textsQwen3_8b() -> Texts {
        Texts(
            summary: String(localized: "Solide généraliste, encore fluide sur un Mac correctement équipé.", comment: "Présentation du modèle d'IA local « Qwen3 8B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Bonne qualité de réponse", comment: "Point fort du modèle d'IA local « Qwen3 8B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Toujours utilisable en usage interactif", comment: "Point fort du modèle d'IA local « Qwen3 8B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Sensiblement plus lent que les tailles 3B et moins", comment: "Compromis du modèle d'IA local « Qwen3 8B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
                String(localized: "~4,5 Go à télécharger", comment: "Compromis du modèle d'IA local « Qwen3 8B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange). « Go » = gigaoctets (GB en anglais) ; « ~ » = environ."),
            ]
        )
    }

    private static func textsQwen3_14b() -> Texts {
        Texts(
            summary: String(localized: "Raisonnement nettement meilleur, pour Mac Pro/Max bien équipé.", comment: "Présentation du modèle d'IA local « Qwen3 14B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Qualité de réponse avancée", comment: "Point fort du modèle d'IA local « Qwen3 14B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Bon choix pour un Mac 24-32 Go", comment: "Point fort du modèle d'IA local « Qwen3 14B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Téléchargement conséquent (~8 Go)", comment: "Compromis du modèle d'IA local « Qwen3 14B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange). « Go » = gigaoctets (GB en anglais) ; « ~ » = environ."),
                String(localized: "Latence perceptible sur du matériel plus modeste", comment: "Compromis du modèle d'IA local « Qwen3 14B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
            ]
        )
    }

    private static func textsQwen3_30b_a3b() -> Texts {
        Texts(
            summary: String(localized: "Meilleur rapport qualité/vitesse du catalogue : aussi rapide qu'un petit modèle, pour une qualité de modèle bien plus gros.", comment: "Présentation du modèle d'IA local « Qwen3 30B-A3B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Qualité proche d'un gros modèle de 14 milliards de paramètres ou plus", comment: "Point fort du modèle d'IA local « Qwen3 30B-A3B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
                String(localized: "Vitesse proche d'un petit modèle de 4 milliards de paramètres", comment: "Point fort du modèle d'IA local « Qwen3 30B-A3B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Téléchargement volumineux (~17 Go)", comment: "Compromis du modèle d'IA local « Qwen3 30B-A3B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange). « Go » = gigaoctets (GB en anglais) ; « ~ » = environ."),
                String(localized: "Occupe beaucoup de mémoire, même s'il répond vite", comment: "Compromis du modèle d'IA local « Qwen3 30B-A3B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
            ]
        )
    }

    private static func textsQwen3_32b() -> Texts {
        Texts(
            summary: String(localized: "Plafond du catalogue, réservé aux Mac Max/Ultra très équipés. Jamais recommandé par défaut : le gain de qualité face au 30B-A3B ne compense pas la perte de fluidité pour un usage chat.", comment: "Présentation du modèle d'IA local « Qwen3 32B » dans l'écran de choix du modèle, sous son nom. Phrase courte."),
            strengths: [
                String(localized: "Meilleure qualité brute du catalogue", comment: "Point fort du modèle d'IA local « Qwen3 32B » : une ligne de la liste « Points forts » de l'écran de choix du modèle."),
            ],
            tradeoffs: [
                String(localized: "Très lourd à télécharger (~19 Go)", comment: "Compromis du modèle d'IA local « Qwen3 32B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange). « Go » = gigaoctets (GB en anglais) ; « ~ » = environ."),
                String(localized: "Latence sensible même sur du matériel haut de gamme", comment: "Compromis du modèle d'IA local « Qwen3 32B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
                String(localized: "Accessible uniquement via la liste complète, jamais suggéré automatiquement", comment: "Compromis du modèle d'IA local « Qwen3 32B » : une ligne de la liste « Compromis » (ce qu'il faut accepter en échange)."),
            ]
        )
    }
}
