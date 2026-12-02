//
//  DictationAudioSession.swift
//  Triva
//
//  Chantier 2.7, mission R (revue) : rendre la session audio de l'app après la dictée (iPhone, iPad).
//  `CaptureInputSequenceProvider.providerWithSession` configure et active la session audio de l'APP sur iOS (doc Speech).
//  Personne ne la rendait : la musique d'une autre app, coupée par le micro, ne reprenait pas après la dictée.
//  On la désactive avec `.notifyOthersOnDeactivation` quand la DERNIÈRE capture de l'app s'arrête : la session est
//  partagée par toutes les fenêtres, et la désactiver pendant qu'une autre capture tourne la couperait (doc AVAudioSession).
//  Sur Mac, il n'y a pas de session audio d'app : rien à faire.
//  La lecture à voix haute a sa propre session (`usesApplicationAudioSession = false`) : elle n'est pas touchée.
//  NON VÉRIFIÉ sur appareil (essai de Ben : musique en cours, dicter, vérifier qu'elle reprend).
//

import Foundation
import os
import Synchronization
#if os(iOS)
import AVFAudio
#endif

/// Compte les captures du micro ouvertes dans toute l'app. Logique pure, testée.
nonisolated final class DictationAudioSessionLease: Sendable {
    /// Le compteur partagé par toutes les fenêtres.
    static let shared = DictationAudioSessionLease()

    private let openCaptures = Mutex(0)

    init() {}

    /// Une capture vient de démarrer.
    func acquire() {
        openCaptures.withLock { $0 += 1 }
    }

    /// Une capture s'est arrêtée. `true` si c'était la dernière : la session peut être rendue.
    func release() -> Bool {
        openCaptures.withLock { count in
            guard count > 0 else { return false }
            count -= 1
            return count == 0
        }
    }
}

nonisolated enum DictationAudioSession {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Triva", category: "Voice")

    /// Désactive la session audio de l'app et prévient les autres apps qu'elles peuvent reprendre (iOS, iPadOS).
    /// Bloquant : appelé depuis l'acteur du transcripteur, jamais depuis le main actor. Aucun texte de l'utilisateur
    /// n'est journalisé, seulement le code d'erreur.
    static func deactivate() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            let code = (error as NSError).code
            logger.notice("Session audio : désactivation refusée (code \(code, privacy: .public))")
        }
        #endif
    }
}
