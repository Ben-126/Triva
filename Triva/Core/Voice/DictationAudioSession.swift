//
//  DictationAudioSession.swift
//  Triva
//
//  Chantier 2.7, mission R (revue) : rendre la session audio de l'app après la dictée (iPhone, iPad).
//  `CaptureInputSequenceProvider.providerWithSession` configure la session audio de l'APP sur iOS (doc Speech), et
//  `AVCaptureSession` la met en PlayAndRecord sans mélange (en-tête SDK : `automaticallyConfiguresApplicationAudioSession`
//  et `configuresApplicationAudioSessionToMixWithOthers` valent YES et NO par défaut) : la musique d'une autre app est
//  interrompue. On la désactive avec `.notifyOthersOnDeactivation` quand la DERNIÈRE dictée de l'app se termine : la
//  session est partagée par toutes les fenêtres, et la désactiver pendant qu'une autre capture tourne la couperait.
//  Sur Mac, il n'y a pas de session audio d'app : rien à faire.
//  La lecture à voix haute a sa propre session (`usesApplicationAudioSession = false`) : elle n'est pas touchée.
//
//  Mission MV (essai de Ben du 02/12 : Spotify ne reprend pas) : la session est aussi rendue par une dictée abandonnée
//  avant l'ouverture du micro, et chaque étape est journalisée (catégorie « voice », voir `VoiceLog`) pour que le
//  prochain essai dise laquelle des causes restantes est la bonne. Reprendre la lecture reste la décision de l'autre
//  app : le système ne fait que la prévenir (« shouldResume »).
//

import Foundation
import Synchronization
import os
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

    /// Fin d'une dictée qui a touché la session audio. `wasRunning` : son micro était ouvert (elle compte dans le bail).
    /// `true` si plus aucune capture n'est ouverte dans l'app : la session peut être rendue. Une dictée abandonnée avant
    /// l'ouverture du micro ne fait pas baisser le compteur des autres fenêtres.
    func endCapture(wasRunning: Bool) -> Bool {
        if wasRunning { return release() }
        return openCaptures.withLock { $0 == 0 }
    }
}

nonisolated enum DictationAudioSession {
    /// Délai avant de regarder si l'autre app a repris sa lecture (pour le journal seulement).
    static let otherAudioCheckDelay: Duration = .milliseconds(1500)

    /// Désactive la session audio de l'app et prévient les autres apps qu'elles peuvent reprendre (iOS, iPadOS).
    /// Bloquant : appelé depuis l'acteur du transcripteur, jamais depuis le main actor. Aucun texte de l'utilisateur
    /// n'est journalisé, seulement des états et des codes d'erreur.
    static func deactivate() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            VoiceLog.logger.notice("Session audio : désactivée, les autres apps sont prévenues")
        } catch {
            let code = (error as NSError).code
            VoiceLog.logger.notice("Session audio : désactivation refusée (code \(code, privacy: .public))")
        }
        Task.detached {
            try? await Task.sleep(for: otherAudioCheckDelay)
            let session = AVAudioSession.sharedInstance()
            let other = session.isOtherAudioPlaying
            let hint = session.secondaryAudioShouldBeSilencedHint
            VoiceLog.logger.notice(
                "Session audio : 1,5 s après, autre audio en cours \(other, privacy: .public), audio principal d'une autre app \(hint, privacy: .public)"
            )
        }
        #endif
    }

    /// Journalise la configuration de la session de l'app (catégorie, mode, options) : aucune donnée de l'utilisateur.
    static func logConfiguration(stage: String) {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        let options = session.categoryOptions
        VoiceLog.logger.notice("""
            Session audio (\(stage, privacy: .public)) : catégorie \(session.category.rawValue, privacy: .public), \
            mode \(session.mode.rawValue, privacy: .public), options \(options.rawValue, privacy: .public) \
            (mélange \(options.contains(.mixWithOthers), privacy: .public), baisse les autres \(options.contains(.duckOthers), privacy: .public)), \
            autre audio en cours \(session.isOtherAudioPlaying, privacy: .public)
            """)
        #endif
    }
}

/// Mission MV : trace les activations et désactivations de la session audio de l'app (notifications d'OS 27). C'est le
/// seul moyen de voir si la session était DÉJÀ inactive (rendue par la capture elle-même, sans prévenir les autres
/// apps) avant que Triva la désactive. Démarré une fois, à la première dictée.
enum DictationAudioSessionMonitor {
    #if os(iOS)
    private static var tokens: [NotificationCenter.ObservationToken] = []
    #endif

    static func startIfNeeded() {
        #if os(iOS)
        guard tokens.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        let center = NotificationCenter.default
        tokens.append(center.addObserver(of: session, for: .didBecomeActive) { _ in
            VoiceLog.logger.notice("Session audio : devenue active")
        })
        tokens.append(center.addObserver(of: session, for: .didBecomeInactive) { message in
            switch message.deactivationResult {
            case .appDeactivated:
                VoiceLog.logger.notice("Session audio : devenue inactive (par l'app)")
            case .systemInterruption(let context):
                VoiceLog.logger.notice("Session audio : devenue inactive (interruption, raison \(context.reason.rawValue, privacy: .public))")
            @unknown default:
                VoiceLog.logger.notice("Session audio : devenue inactive (cause inconnue)")
            }
        })
        #endif
    }
}
