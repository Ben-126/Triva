//
//  SpeakAnswerPresentation.swift
//  Triva
//
//  Chantier 2.7 (mission D) : ce que montrent les boutons de lecture sous une réponse, en logique pure.
//  Tous les libellés sont validés par Ben le 2027-01-01 (spec 2.7 §4.3). Ils servent d'étiquettes VoiceOver et
//  d'infobulles Mac : le bouton principal CHANGE de libellé selon l'état (pas d'annonce VoiceOver au démarrage,
//  elle serait dite par-dessus la lecture).
//

import SwiftUI

/// Une réponse que l'on peut lire : son identifiant et le texte à dire (TL;DR puis corps, jamais le raisonnement
/// ni les sources, voir `SpokenAnswerText`). Le découpage en énoncés ne se fait qu'au toucher.
struct SpeakableAnswer: Equatable {
    let answerID: UUID
    let tldr: String?
    let body: String

    init(answerID: UUID, tldr: String?, body: String) {
        self.answerID = answerID
        self.tldr = tldr
        self.body = body
    }

    init(message: ChatViewModel.Message) {
        self.init(answerID: message.id, tldr: message.segments.tldr, body: message.segments.body)
    }
}

enum SpeakAnswerPresentation {
    struct Control: Equatable {
        let title: String
        let symbolName: String
        let identifier: String
    }

    enum TapAction: Equatable {
        /// Rien n'est lu pour cette réponse : lancer la lecture.
        case play
        /// Elle est lue ou en pause : basculer.
        case togglePause
    }

    // Textes validés par Ben le 2027-01-01.
    static let speakTitle = String(localized: "Écouter la réponse", comment: "Bouton sous la réponse de l'IA : lit la réponse à voix haute.")
    static let pauseTitle = String(localized: "Mettre en pause", comment: "Bouton sous la réponse de l'IA : met en pause la lecture à voix haute.")
    static let resumeTitle = String(localized: "Reprendre", comment: "Verbe à l'infinitif. Deux usages : bouton du widget moyen qui rouvre la dernière conversation, et bouton sous la réponse de l'IA qui reprend la lecture à voix haute mise en pause.")
    static let stopTitle = String(localized: "Arrêter la lecture", comment: "Bouton sous la réponse de l'IA : arrête la lecture à voix haute.")

    static let primaryIdentifier = "chat.speakAnswer"
    static let stopIdentifier = "chat.stopSpeaking"

    static let stop = Control(title: stopTitle, symbolName: "stop.fill", identifier: stopIdentifier)

    static func primary(for state: SpeechPlaybackCenter.PlaybackState?) -> Control {
        switch state {
        case nil: Control(title: speakTitle, symbolName: "speaker.wave.2", identifier: primaryIdentifier)
        case .speaking: Control(title: pauseTitle, symbolName: "pause.fill", identifier: primaryIdentifier)
        case .paused: Control(title: resumeTitle, symbolName: "play.fill", identifier: primaryIdentifier)
        }
    }

    /// « Arrêter la lecture » n'existe que pendant la lecture (ou la pause) de CETTE réponse.
    static func showsStop(for state: SpeechPlaybackCenter.PlaybackState?) -> Bool {
        state != nil
    }

    static func tapAction(for state: SpeechPlaybackCenter.PlaybackState?) -> TapAction {
        state == nil ? .play : .togglePause
    }
}

/// Mise en page de la rangée d'actions sous la réponse.
enum AnswerActionsLayout {
    /// À partir de AX3, la rangée passe sur deux lignes (Copier, Partager, Glisser / Écouter, Arrêter) : cinq
    /// cibles de 44 pt agrandies ne tiennent plus sur la largeur d'un iPhone.
    static func usesTwoRows(for size: DynamicTypeSize) -> Bool {
        size >= .accessibility3
    }
}

/// Quand la lecture se met en pause toute seule. Décision de Ben (26/11) : en pause quand l'app passe en
/// arrière-plan (aucun mode audio d'arrière-plan). Spec §1 : sur Mac, rien n'est suspendu, la lecture continue.
enum SpeechBackgroundPause {
    #if os(iOS)
    static let platformPausesInBackground = true
    #else
    static let platformPausesInBackground = false
    #endif

    /// `.background` seulement : `.inactive` passe aussi à l'ouverture du Centre de contrôle ou du sélecteur d'apps,
    /// ce n'est pas encore une sortie de l'app. Seule la fenêtre qui montre la réponse LUE agit : une autre fenêtre
    /// qui passe en arrière-plan ne coupe pas la lecture.
    static func shouldPause(
        on phase: ScenePhase,
        isThisAnswerSpeaking: Bool,
        platformPausesInBackground: Bool = SpeechBackgroundPause.platformPausesInBackground
    ) -> Bool {
        platformPausesInBackground && isThisAnswerSpeaking && phase == .background
    }
}
