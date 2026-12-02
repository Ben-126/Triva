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
    static let toggleTitle = String(
        localized: "Synchroniser avec iCloud",
        comment: "Libellé de l'interrupteur qui synchronise l'historique et les favoris via iCloud (service d'Apple)."
    )
    static let toggleDetail = String(
        localized: "Ton historique et tes favoris sur tes appareils connectés au même compte iCloud. Ils sont gardés dans ton iCloud, pas chez Triva.",
        comment: "Explication sous l'interrupteur iCloud. Tutoiement voulu."
    )

    static let stopConfirmationTitle = String(
        localized: "Arrêter la synchronisation ?",
        comment: "Titre de la confirmation pour arrêter la synchronisation iCloud. Garder le point d'interrogation final tel que la langue le demande."
    )
    static let stopConfirmationMessage = String(
        localized: "Tes conversations restent sur cet appareil et dans ton iCloud.",
        comment: "Message de la confirmation pour arrêter la synchronisation iCloud. Tutoiement voulu."
    )
    static let stopButton = String(
        localized: "Arrêter la synchronisation",
        comment: "Bouton de confirmation qui arrête la synchronisation iCloud."
    )

    // MARK: États du compte (spec §4 ; `restricted` et l'attente : textes « à valider »)

    static let noAccountText = String(
        localized: "Aucun compte iCloud sur cet appareil.",
        comment: "État de la synchronisation iCloud : l'appareil n'est connecté à aucun compte iCloud."
    )
    static let restrictedText = String(
        localized: "iCloud est limité sur cet appareil. Tes données restent sur cet appareil.",
        comment: "État de la synchronisation iCloud : iCloud est restreint (contrôle parental ou gestion d'entreprise). Tutoiement voulu."
    )
    static let unavailableText = String(
        localized: "iCloud est indisponible pour le moment. Tes données restent sur cet appareil.",
        comment: "État de la synchronisation iCloud : iCloud ne répond pas pour le moment. Tutoiement voulu."
    )
    static let syncingText = String(
        localized: "Synchronisation…",
        comment: "État de la synchronisation iCloud : en cours."
    )
    static let failureText = String(
        localized: "La synchronisation a rencontré un problème. Tes données restent sur cet appareil.",
        comment: "État de la synchronisation iCloud : une erreur est survenue. Tutoiement voulu."
    )
    static let waitingText = String(
        localized: "En attente de la première synchronisation.",
        comment: "État de la synchronisation iCloud : activée, mais aucune synchronisation n'a encore eu lieu."
    )
    static let reopenFailedText = String(
        localized: "Triva n'a pas pu changer le mode de synchronisation. Tes données n'ont pas bougé. Réessaie ; si cela se reproduit, redémarre l'app.",
        comment: "Erreur : l'app n'a pas pu activer ou désactiver la synchronisation iCloud. Tutoiement voulu."
    )
    static let notInThisBuildText = String(
        localized: "La synchronisation iCloud n'est pas disponible dans cette version de Triva.",
        comment: "Message : la synchronisation iCloud n'est pas disponible dans cette version de l'app."
    )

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
        if calendar.isDate(date, inSameDayAs: now) {
            return String(
                localized: "Synchronisé à \(time)",
                comment: "État de la synchronisation iCloud, le jour même. L'espace réservé est l'heure de la dernière synchronisation (ex. 14:02)."
            )
        }
        let day = date.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide)
        )
        return String(
            localized: "Synchronisé le \(day) à \(time)",
            comment: "État de la synchronisation iCloud, un autre jour. Premier espace réservé : le jour et le mois (ex. 25 novembre). Second : l'heure (ex. 09:05)."
        )
    }
}
