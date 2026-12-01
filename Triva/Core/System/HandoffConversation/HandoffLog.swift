//
//  HandoffLog.swift
//  Triva
//
//  Mission HF (01/12) : journal de diagnostic de Handoff, pour l'essai réel de Ben sur deux appareils.
//
//  Sous-système `com.benpodrojsky.Triva`, catégorie `handoff`. Niveau `notice` ou `info` : visibles par `log stream` sans
//  option de débogage. JAMAIS le texte d'une question, d'une réponse ou d'une source : seulement des étapes, des tailles, des
//  durées, des codes d'erreur et des booléens. L'identifiant de conversation reste privé (masqué hors débogage).
//
//  Mac :    log stream --predicate 'subsystem == "com.benpodrojsky.Triva" AND category == "handoff"' --level info --style compact
//  iPhone : app Console du Mac, iPhone branché par câble, recherche `subsystem:com.benpodrojsky.Triva category:handoff`.
//

import Foundation
import os

nonisolated enum HandoffLog {
    static let subsystem = "com.benpodrojsky.Triva"
    static let category = "handoff"
    static let logger = Logger(subsystem: subsystem, category: category)

    /// Millisecondes écoulées depuis `start`, pour dire combien de temps une étape a pris.
    static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = ContinuousClock.now - start
        return Int(elapsed.components.seconds * 1_000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
    }

    /// Une erreur décrite sans contenu : son domaine et son code (ou le cas de `HandoffTransferError`).
    static func describe(_ error: any Error) -> String {
        if let transfer = error as? HandoffTransferError { return "HandoffTransferError.\(transfer)" }
        if error is CancellationError { return "CancellationError" }
        let nsError = error as NSError
        return "\(nsError.domain)#\(nsError.code)"
    }
}
