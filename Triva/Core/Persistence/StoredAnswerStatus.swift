//
//  StoredAnswerStatus.swift
//  Triva
//
//  Mission W32 (08/12) : une réponse interrompue ou en échec le reste une fois enregistrée.
//

import Foundation

/// Issue d'une réponse ENREGISTRÉE : terminée, interrompue (Stop, arrière-plan, écran quitté) ou en échec (erreur du
/// moteur ou du réseau après un début de texte). Les deux dernières gardent le texte déjà écrit.
///
/// Stockée en `String` brut (`StoredMessage.answerStatusRaw`, `StoredFavorite.answerStatusRaw`), comme le rôle : une
/// valeur vide (message écrit avant W32, rempli par la migration légère) ou inconnue (écrite par une version
/// ultérieure) se lit `.completed`. C'est la lecture d'avant W32, jamais une marque d'échec inventée.
nonisolated enum StoredAnswerStatus: String, Sendable, Codable, CaseIterable, Equatable {
    case completed
    case interrupted
    case failed

    /// Lecture tolérante d'une valeur brute : vide, absente ou inconnue = terminée.
    init(storedRawValue: String?) {
        self = storedRawValue.flatMap(Self.init(rawValue:)) ?? .completed
    }
}
