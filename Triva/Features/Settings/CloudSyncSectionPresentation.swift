//
//  CloudSyncSectionPresentation.swift
//  Triva
//
//  Chantier 2.3 (mission K3) : ce que la section « iCloud » des Réglages montre, en logique pure (testable sans
//  CloudKit, sans base, sans fuseau horaire de la machine).
//
//  Tous les textes sont ceux de la spec 2.3 §4 ou, quand elle n'en donne pas, des textes sobres « à valider par Ben ».
//

import Foundation

nonisolated enum CloudSyncSectionPresentation {
    // MARK: Visibilité

    /// La section n'existe que si l'app a un conteneur CloudKit. Aujourd'hui (compte Apple gratuit) il n'y en a pas :
    /// `CloudSyncConfiguration.containerIdentifier == nil`, la section reste invisible.
    static func isVisible(containerIdentifier: String?) -> Bool {
        containerIdentifier?.isEmpty == false
    }

    // MARK: Textes fixes (spec 2.3 §4)

    static let header = "iCloud"
    static let toggleTitle = "Synchroniser avec iCloud"
    static let toggleDetail =
        "Ton historique et tes favoris sur tes appareils connectés au même compte iCloud. Ils sont gardés dans ton iCloud, pas chez Triva."

    static let stopConfirmationTitle = "Arrêter la synchronisation ?"
    static let stopConfirmationMessage = "Tes conversations restent sur cet appareil et dans ton iCloud."
    static let stopButton = "Arrêter la synchronisation"

    // MARK: États du compte (spec §4 ; `restricted` et l'attente : textes « à valider »)

    static let noAccountText = "Aucun compte iCloud sur cet appareil."
    static let restrictedText = "iCloud est limité sur cet appareil. Tes données restent sur cet appareil."
    static let unavailableText = "iCloud est indisponible pour le moment. Tes données restent sur cet appareil."
    static let syncingText = "Synchronisation…"
    static let failureText = "La synchronisation a rencontré un problème. Tes données restent sur cet appareil."
    static let waitingText = "En attente de la première synchronisation."
    static let reopenFailedText =
        "Triva n'a pas pu changer le mode de synchronisation. Tes données n'ont pas bougé. Réessaie ; si cela se reproduit, redémarre l'app."
    static let notInThisBuildText = "La synchronisation iCloud n'est pas disponible dans cette version de Triva."

    /// Texte d'un compte qui ne permet pas de synchroniser ; `nil` quand le compte est utilisable.
    static func accountText(for state: CloudAccountState) -> String? {
        switch state {
        case .available: nil
        case .noAccount: noAccountText
        case .restricted: restrictedText
        case .temporarilyUnavailable, .undetermined: unavailableText
        }
    }

    /// Message affiché quand allumer ou éteindre n'a pas pu se faire.
    static func message(for error: CloudSyncController.ChangeError) -> String {
        switch error {
        case .unavailable: notInThisBuildText
        case .accountUnavailable(let state): accountText(for: state) ?? unavailableText
        case .reopenFailed: reopenFailedText
        }
    }

    // MARK: Ligne d'état

    /// Ligne sous le réglage. `nil` quand rien n'est à dire (synchronisation éteinte).
    /// Ordre : compte inutilisable, synchronisation en cours, erreur, dernière synchronisation, attente.
    static func statusText(
        isEnabled: Bool,
        account: CloudAccountState,
        isSyncing: Bool,
        lastSuccessfulSync: Date?,
        hasError: Bool,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String? {
        guard isEnabled else { return nil }
        if let accountText = accountText(for: account) { return accountText }
        if isSyncing { return syncingText }
        if hasError { return failureText }
        guard let lastSuccessfulSync else { return waitingText }
        return syncedText(at: lastSuccessfulSync, now: now, calendar: calendar, locale: locale)
    }

    /// « Synchronisé à 14:02 » le jour même, « Synchronisé le 25 novembre à 09:05 » sinon.
    static func syncedText(at date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let time = date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        )
        if calendar.isDate(date, inSameDayAs: now) { return "Synchronisé à \(time)" }
        let day = date.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide)
        )
        return "Synchronisé le \(day) à \(time)"
    }
}
