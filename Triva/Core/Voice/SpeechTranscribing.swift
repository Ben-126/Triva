//
//  SpeechTranscribing.swift
//  Triva
//
//  Spec 2.7 (voix), §2 : ce que le contrôleur de dictée attend d'un transcripteur. Le vrai
//  (`SystemSpeechTranscriber`) ouvre le micro ; les tests en injectent un faux.
//

import Foundation

/// Un résultat de la reconnaissance : provisoire (remplacé au suivant) ou final.
nonisolated struct DictationChunk: Equatable, Sendable {
    let text: String
    let isFinal: Bool

    init(text: String, isFinal: Bool) {
        self.text = text
        self.isFinal = isFinal
    }

    /// Le système renvoie un `AttributedString` ; on ne garde que le texte.
    init(_ attributed: AttributedString, isFinal: Bool) {
        self.init(text: String(attributed.characters), isFinal: isFinal)
    }
}

/// État du modèle de reconnaissance de la langue demandée.
nonisolated enum DictationReadiness: Equatable, Sendable {
    /// Installé : on peut écouter tout de suite.
    case ready
    /// À télécharger d'abord (une fois, depuis Apple) : appeler `installModel(progress:)`.
    case modelDownloadRequired
}

/// Reconnaissance vocale SUR L'APPAREIL. Ordre d'emploi : `prepare`, puis `installModel` si besoin,
/// puis `transcribe`. `stop()` termine proprement (les derniers résultats finalisés arrivent encore
/// dans le flux, qui se termine ensuite) ; `cancel()` coupe tout.
nonisolated protocol SpeechTranscribing: Sendable {
    /// Vérifie que la langue est prise en charge et dit si le modèle est installé.
    /// Lance `DictationFailure.localeUnsupported` si la langue n'est pas prise en charge.
    func prepare(locale: Locale) async throws -> DictationReadiness

    /// Télécharge et installe le modèle ; `progress` reçoit une fraction entre 0 et 1.
    /// Lance `DictationFailure.modelDownloadFailed` en cas d'échec.
    func installModel(progress: @escaping @Sendable (Double) -> Void) async throws

    /// Ouvre le micro et renvoie les résultats au fil de l'eau. Le flux se termine après `stop()`
    /// ou `cancel()`, ou avec une erreur (`DictationFailure` ou erreur du système).
    func transcribe() async throws -> AsyncThrowingStream<DictationChunk, any Error>

    func stop() async
    func cancel() async
}
