//
//  SpeechPresenceTracker.swift
//  Triva
//
//  Chantier 2.7 (mission D) : « le message disparaît -> la lecture s'arrête ». Un bouton qui quitte l'écran ne veut
//  pas toujours dire que la réponse a disparu :
//  - iPhone Duo plié/déplié : la vue du chat est REMPLACÉE ; l'ancienne disparaît, la nouvelle apparaît ;
//  - iPad, Mac : deux fenêtres peuvent montrer la même conversation, et en fermer une ne doit pas couper l'autre.
//  On compte donc les vues présentes par réponse, et on n'arrête qu'à la fin d'un court délai de grâce si le
//  compteur est encore à zéro. Un numéro de génération écarte les délais périmés (disparition, retour, nouvelle
//  disparition : seul le dernier délai compte).
//  Logique pure ; le délai et l'arrêt sont injectés (le test déclenche lui-même la fin du délai).
//

import Foundation

final class SpeechPresenceTracker {
    /// Assez long pour laisser la nouvelle vue apparaître après un pliage du Duo, assez court pour que le son ne
    /// continue pas au-dessus d'un écran qui n'a plus la réponse.
    nonisolated static let grace: Duration = .milliseconds(400)

    /// Partagé par toutes les fenêtres : une seule lecture dans toute l'app.
    static let shared = SpeechPresenceTracker(
        stop: { SpeechPlaybackCenter.shared.stop(answerID: $0) },
        scheduleGraceEnd: SpeechPresenceTracker.scheduleAfterGrace
    )

    private let stop: (UUID) -> Void
    private let scheduleGraceEnd: (UUID, @escaping @MainActor () -> Void) -> Void
    private var counts: [UUID: Int] = [:]
    private var generations: [UUID: Int] = [:]

    init(
        stop: @escaping (UUID) -> Void,
        scheduleGraceEnd: @escaping (UUID, @escaping @MainActor () -> Void) -> Void
    ) {
        self.stop = stop
        self.scheduleGraceEnd = scheduleGraceEnd
    }

    /// Une vue affichant cette réponse vient d'apparaître.
    func appeared(_ answerID: UUID) {
        counts[answerID, default: 0] += 1
    }

    /// Une vue affichant cette réponse vient de disparaître. Si c'était la dernière, la lecture de cette réponse
    /// s'arrête à la fin du délai, sauf si une vue est revenue entre-temps.
    func disappeared(_ answerID: UUID) {
        let remaining = max(0, (counts[answerID] ?? 0) - 1)
        counts[answerID] = remaining
        guard remaining == 0 else { return }
        let generation = (generations[answerID] ?? 0) + 1
        generations[answerID] = generation
        scheduleGraceEnd(answerID) { [weak self] in
            self?.graceEnded(answerID, generation: generation)
        }
    }

    private func graceEnded(_ answerID: UUID, generation: Int) {
        guard generations[answerID] == generation, (counts[answerID] ?? 0) == 0 else { return }
        counts[answerID] = nil
        generations[answerID] = nil
        stop(answerID)
    }

    private nonisolated static func scheduleAfterGrace(_ answerID: UUID, _ fire: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: grace)
            await fire()
        }
    }
}
