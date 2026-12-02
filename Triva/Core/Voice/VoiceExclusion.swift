//
//  VoiceExclusion.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §2 : règle d'exclusion entre le micro et la lecture à voix haute. Pure :
//  `VoiceCoordinator` exécute les actions.
//  - ouvrir le micro COUPE la lecture, et ARRÊTE la dictée des autres fenêtres (revue R : « le dernier gagne », le texte
//    déjà reconnu y est gardé ; sinon deux captures écoutaient la même voix et l'écrivaient dans deux brouillons) ;
//  - lancer une lecture ARRÊTE la dictée ;
//  - l'app passe en arrière-plan : la lecture se met en PAUSE (décision de Ben), la dictée s'arrête en gardant le texte reconnu.
//

import Foundation

nonisolated enum VoiceExclusion {

    enum Event: Equatable, Sendable {
        case microphoneOpening
        case playbackStarted
        case sceneEnteredBackground
    }

    enum Action: Equatable, Sendable {
        case stopPlayback
        case pausePlayback
        case stopDictation
        /// Toutes les dictées SAUF celle qui ouvre le micro.
        case stopOtherDictations
    }

    static func actions(for event: Event) -> [Action] {
        switch event {
        case .microphoneOpening: [.stopPlayback, .stopOtherDictations]
        case .playbackStarted: [.stopDictation]
        case .sceneEnteredBackground: [.pausePlayback, .stopDictation]
        }
    }
}
