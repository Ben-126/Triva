//
//  HandoffStreamTypes.swift
//  Triva
//
//  Chantier 2.3 (mission H2) : les flux de continuation tels que le système les donne, et les échecs possibles d'un transfert.
//  Mission HF (01/12) : l'ancienne pompe bloquante (`HandoffStreamPump`) est remplacée par `HandoffStreamChannel` (flux
//  programmés sur un run loop) et `HandoffDeadline` (délai qui ne dépend jamais des flux).
//

import Foundation

/// Les deux bouts d'un côté de la connexion : ce que le système donne à chaque appareil.
/// `@unchecked Sendable` : `InputStream` et `OutputStream` ne le sont pas, mais une fois remis à `HandoffStreamChannel`, ils ne
/// sont plus touchés que par le fil de ce canal.
nonisolated struct HandoffStreamPair: @unchecked Sendable {
    let input: InputStream
    let output: OutputStream
}

nonisolated enum HandoffTransferError: Error, Equatable, Sendable {
    case timedOut
    case cancelled
    /// L'autre appareil a fermé ou coupé avant la fin.
    case closedEarly
    /// Contenu annoncé plus grand que le plafond : refusé sans lire le contenu.
    case tooLarge
    /// Signature ou version du protocole inconnue.
    case badFrame
    /// Le système n'a pas donné de flux (`getContinuationStreams` en erreur, ou rien à temps).
    case noStreams
    case invalidSnapshot(HandoffSnapshotError)
}
