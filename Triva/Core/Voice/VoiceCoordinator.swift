//
//  VoiceCoordinator.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §2 : fait respecter `VoiceExclusion` entre les contrôleurs de dictée (un par fenêtre)
//  et le centre de lecture (un seul pour toute l'app, `SpeechPlaybackCenter.shared`).
//  - Le micro qui s'ouvre appelle `microphoneWillOpen()` (le contrôleur le fait avant de démarrer).
//  - Une lecture lancée par un bouton « Écouter » n'appelle personne : on observe `playback.current` (`Observations`) et on
//    réagit à l'APPARITION d'une lecture (identifiant nouveau et non nul). Le passage à `nil` (arrêt, y compris celui que
//    provoque le micro) et pause/reprise (même identifiant) sont ignorés : pas de boucle.
//  - L'arrière-plan de l'APPLICATION (iPhone, iPad ; notification système) pause la lecture et arrête les dictées, que `ChatView`
//    soit montée ou non : la lecture est globale. Sur Mac (aucune notification), rien n'est suspendu.
//  - Les contrôleurs sont tenus faiblement : le coordinateur ne retient jamais une fenêtre fermée.
//

import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

@MainActor
final class VoiceCoordinator {
    static let shared = VoiceCoordinator(playback: .shared)

    private struct WeakController {
        weak var controller: DictationController?
    }

    private let playback: SpeechPlaybackCenter
    private var controllers: [WeakController] = []
    @ObservationIgnored private var observation: Task<Void, Never>?

    /// Notification de passage en arrière-plan : iOS et iPadOS seulement.
    nonisolated static var systemBackgroundNotification: Notification.Name? {
        #if os(iOS)
        UIApplication.didEnterBackgroundNotification
        #else
        nil
        #endif
    }

    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored private var backgroundObserver: (any NSObjectProtocol)?

    /// Le nom et le centre de notifications sont injectables : un test poste un nom maison sur un centre privé.
    init(
        playback: SpeechPlaybackCenter,
        notificationCenter: NotificationCenter = .default,
        backgroundNotification: Notification.Name? = VoiceCoordinator.systemBackgroundNotification
    ) {
        self.playback = playback
        self.notificationCenter = notificationCenter
        if let backgroundNotification {
            backgroundObserver = notificationCenter.addObserver(forName: backgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applicationEnteredBackground() }
            }
        }
    }

    isolated deinit {
        observation?.cancel()
        if let backgroundObserver { notificationCenter.removeObserver(backgroundObserver) }
    }

    /// Fait exister le coordinateur dès le lancement de la session : une lecture lancée par un bouton ne passe jamais par lui,
    /// et la pause d'arrière-plan doit marcher même sans dictée.
    static func activate() {
        _ = shared
    }

    /// Un contrôleur de dictée s'annonce (à son premier démarrage) ; l'observation de la lecture commence alors.
    func register(_ controller: DictationController) {
        controllers.removeAll { $0.controller == nil }
        if !controllers.contains(where: { $0.controller === controller }) {
            controllers.append(WeakController(controller: controller))
        }
        startObservingPlaybackIfNeeded()
    }

    /// Avant d'ouvrir le micro : la lecture en cours (même en pause) est coupée, et la dictée des AUTRES fenêtres
    /// s'arrête en gardant son texte (`opener` n'est jamais arrêté).
    func microphoneWillOpen(by opener: DictationController? = nil) {
        DictationAudioSessionMonitor.startIfNeeded()
        perform(VoiceExclusion.actions(for: .microphoneOpening), dictation: nil, opener: opener)
    }

    /// La scène de `controller` passe en arrière-plan (iPhone et iPad ; sur Mac rien n'est suspendu).
    func sceneEnteredBackground(for controller: DictationController) {
        perform(VoiceExclusion.actions(for: .sceneEnteredBackground), dictation: controller)
    }

    // MARK: - Interne

    private func applicationEnteredBackground() {
        perform(VoiceExclusion.actions(for: .sceneEnteredBackground), dictation: nil)
    }

    private func playbackStarted() {
        perform(VoiceExclusion.actions(for: .playbackStarted), dictation: nil)
    }

    private func perform(
        _ actions: [VoiceExclusion.Action],
        dictation single: DictationController?,
        opener: DictationController? = nil
    ) {
        for action in actions {
            switch action {
            case .stopPlayback: playback.stop()
            case .pausePlayback: playback.pause()
            case .stopDictation:
                if let single {
                    single.stop()
                } else {
                    controllers.compactMap(\.controller).forEach { $0.stop() }
                }
            case .stopOtherDictations:
                controllers.compactMap(\.controller).filter { $0 !== opener }.forEach { $0.stop() }
            }
        }
    }

    private func startObservingPlaybackIfNeeded() {
        guard observation == nil else { return }
        let playback = playback
        let stream = Observations { playback.current?.answerID }
        observation = Task { [weak self] in
            var previous: UUID?
            for await answerID in stream {
                if let answerID, answerID != previous { self?.playbackStarted() }
                previous = answerID
            }
        }
    }
}
