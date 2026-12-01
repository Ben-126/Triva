//
//  DictationEndpointPolicy.swift
//  Triva
//
//  Spec 2.7 (voix), §2 : fin automatique de la dictée. Pure : les instants sont fournis par
//  l'appelant, la politique ne lit jamais l'horloge elle-même (les tests avancent le temps à la main).
//

import Foundation

/// Décision prise à un instant donné.
nonisolated enum DictationEndpointDecision: Equatable, Sendable {
    case keepListening
    case stop(DictationEndpointReason)
}

nonisolated struct DictationEndpointPolicy: Equatable, Sendable {

    /// Arrêt après ce délai sans nouveau résultat, une fois qu'il y a du texte.
    static let silenceAfterSpeech: Duration = .milliseconds(2_500)
    /// Arrêt après ce délai sans aucune parole.
    static let noSpeech: Duration = .seconds(8)
    /// Arrêt après ce délai au total (limite du préréglage `progressiveShortDictation`, « about a minute »).
    static let maxDuration: Duration = .seconds(60)

    /// Instant où le micro s'est ouvert (état `listening`, pas la préparation du modèle).
    let startedAt: ContinuousClock.Instant
    /// Instant du dernier résultat contenant du texte ; `nil` tant que rien n'a été dit.
    let lastTextAt: ContinuousClock.Instant?

    init(startedAt: ContinuousClock.Instant) {
        self.init(startedAt: startedAt, lastTextAt: nil)
    }

    private init(startedAt: ContinuousClock.Instant, lastTextAt: ContinuousClock.Instant?) {
        self.startedAt = startedAt
        self.lastTextAt = lastTextAt
    }

    /// Une nouvelle politique qui tient compte d'un résultat. Un texte vide ou blanc ne compte pas.
    func recordingResult(text: String, at instant: ContinuousClock.Instant) -> DictationEndpointPolicy {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return self }
        return DictationEndpointPolicy(startedAt: startedAt, lastTextAt: instant)
    }

    /// Arrêt (et pourquoi) ou poursuite de l'écoute, à l'instant donné. Les seuils sont atteints
    /// à l'instant exact (≥). Ordre : « rien dit » avant « 60 s », puis « 60 s » avant « silence ».
    func decision(at now: ContinuousClock.Instant) -> DictationEndpointDecision {
        let elapsed = startedAt.duration(to: now)
        if lastTextAt == nil, elapsed >= Self.noSpeech { return .stop(.noSpeech) }
        if elapsed >= Self.maxDuration { return .stop(.maxDuration) }
        if let lastTextAt, lastTextAt.duration(to: now) >= Self.silenceAfterSpeech {
            return .stop(.silenceAfterSpeech)
        }
        return .keepListening
    }

    /// Délai avant la prochaine échéance possible (0 si déjà atteinte) : permet de dormir juste ce
    /// qu'il faut avant de réévaluer, sans sondage fréquent.
    func timeUntilNextDecision(at now: ContinuousClock.Instant) -> Duration {
        let deadline: ContinuousClock.Instant
        if let lastTextAt {
            deadline = min(lastTextAt.advanced(by: Self.silenceAfterSpeech), startedAt.advanced(by: Self.maxDuration))
        } else {
            deadline = startedAt.advanced(by: Self.noSpeech)
        }
        return max(.zero, now.duration(to: deadline))
    }
}
