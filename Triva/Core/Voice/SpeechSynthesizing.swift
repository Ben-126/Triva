//
//  SpeechSynthesizing.swift
//  Triva
//
//  Chantier 2.7 (mission B) : ce que le centre de lecture demande à un synthétiseur vocal. Un protocole pour que
//  les tests utilisent un faux (aucun test ne produit de son) ; `SystemSpeechSynthesizer` est le vrai.
//

import Foundation

/// Une lecture à faire : les énoncés (un par paragraphe) dans une langue. `playbackID` identifie CETTE lecture :
/// un événement tardif de la lecture précédente (arrêtée ou remplacée) est reconnu et ignoré par le centre.
nonisolated struct SpeechRequest: Sendable, Equatable {
    let playbackID: UUID
    let utterances: [String]
    /// Code BCP-47 (`fr-FR`, `en`…).
    let languageCode: String
}

/// Ce que le synthétiseur annonce de lui-même. Pause, reprise et arrêt demandés par le centre n'y figurent pas :
/// le centre tient son état des valeurs de retour, pas d'un rappel qui pourrait arriver dans le désordre.
nonisolated enum SpeechSynthesisEvent: Sendable, Equatable {
    /// La dernière phrase est finie : fin naturelle de la lecture.
    case finished(UUID)
    /// Le système a coupé la lecture (appel, interruption audio) sans que le centre l'ait demandé.
    case cancelled(UUID)
}

/// Main actor : `AVSpeechSynthesizer` n'est pas `Sendable`, il est créé et utilisé sur le main actor seulement.
@MainActor
protocol SpeechSynthesizing: AnyObject {
    /// Appelé sur le main actor.
    var onEvent: ((SpeechSynthesisEvent) -> Void)? { get set }
    /// Remplace toute lecture en cours par `request`.
    func speak(_ request: SpeechRequest)
    /// `true` si la lecture est bien mise en pause.
    func pause() -> Bool
    /// `true` si la lecture reprend.
    func resume() -> Bool
    /// Arrête tout, immédiatement.
    func stop()
}
