//
//  AutoReadPolicy.swift
//  Triva
//
//  Chantier 2.7 (mission B) : quand une réponse est lue toute seule. Cinq conditions, TOUTES nécessaires :
//  - le réglage est allumé (éteint par défaut) ;
//  - la question a été dictée (même retouchée ensuite au clavier) ;
//  - la réponse est TERMINÉE : rien n'est lu sur `.failed`, `.noReliableSources`, `.interrupted`, ni pendant le flux
//    (en mode Fiable, `CitedAnswerGate` retient le texte jusqu'à la fin, ce que `.completed` couvre) ;
//  - VoiceOver est éteint (il lit déjà l'écran) ;
//  - l'app est au premier plan (aucun mode audio d'arrière-plan, décision de Ben).
//  Logique pure. Le branchement dans la vue est fait par la mission C.
//

import Foundation

nonisolated enum AutoReadPolicy {
    static func shouldRead(
        setting: Bool,
        wasDictated: Bool,
        status: ChatViewModel.Message.Status,
        isVoiceOverRunning: Bool,
        isSceneActive: Bool
    ) -> Bool {
        guard setting, wasDictated, !isVoiceOverRunning, isSceneActive else { return false }
        guard case .completed = status else { return false }
        return true
    }
}
