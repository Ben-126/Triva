//
//  CloudSyncSectionPresentationTests.swift
//  TrivaTests
//
//  Chantier 2.3, K3 : la section « iCloud » des Réglages est CACHÉE tant que l'app n'a pas de conteneur CloudKit
//  (compte Apple gratuit), et ses textes d'état dépendent de l'état du compte. Logique pure, sans CloudKit.
//

import Testing
import Foundation
@testable import Triva

@Suite("Section iCloud des Réglages : visibilité et textes d'état")
struct CloudSyncSectionPresentationTests {
    // Journée de référence : 2026-11-26 14:02 UTC, lue en UTC et en français pour ne pas dépendre du Mac de test.
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private static let french = Locale(identifier: "fr_FR")

    private static func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        let parts = DateComponents(calendar: utc, timeZone: utc.timeZone, year: 2026, month: 11, day: day, hour: hour, minute: minute)
        return utc.date(from: parts) ?? .distantPast
    }

    private static func status(
        enabled: Bool = true,
        account: CloudAccountState = .available,
        syncing: Bool = false,
        lastSync: Date? = nil,
        hasError: Bool = false,
        now: Date = date(26, 15, 0)
    ) -> String? {
        CloudSyncSectionPresentation.statusText(
            isEnabled: enabled,
            account: account,
            isSyncing: syncing,
            lastSuccessfulSync: lastSync,
            hasError: hasError,
            now: now,
            calendar: utc,
            locale: french
        )
    }

    // MARK: Visibilité

    @Test("Sans identifiant de conteneur (nil ou vide), la section est cachée")
    func hiddenWithoutContainer() {
        #expect(!CloudSyncSectionPresentation.isVisible(containerIdentifier: nil))
        #expect(!CloudSyncSectionPresentation.isVisible(containerIdentifier: ""))
    }

    @Test("Avec un identifiant de conteneur, la section est visible")
    func visibleWithContainer() {
        #expect(CloudSyncSectionPresentation.isVisible(containerIdentifier: "iCloud.com.benpodrojsky.Triva"))
    }

    @Test("Aujourd'hui (compte gratuit, aucun conteneur) : la section est invisible dans l'app")
    func invisibleInTheAppToday() {
        #expect(CloudSyncConfiguration.containerIdentifier == nil)
        #expect(!CloudSyncSectionPresentation.isVisible(containerIdentifier: CloudSyncConfiguration.containerIdentifier))
    }

    // MARK: Textes par état du compte

    @Test("Texte du compte iCloud, selon son état", arguments: [
        (CloudAccountState.available, String?.none),
        (.noAccount, "Aucun compte iCloud sur cet appareil."),
        (.restricted, "iCloud est limité sur cet appareil. Tes données restent sur cet appareil."),
        (.temporarilyUnavailable, "iCloud est indisponible pour le moment. Tes données restent sur cet appareil."),
        (.undetermined, "iCloud est indisponible pour le moment. Tes données restent sur cet appareil."),
    ])
    func accountText(state: CloudAccountState, expected: String?) {
        #expect(CloudSyncSectionPresentation.accountText(for: state) == expected)
    }

    // MARK: Ligne d'état

    @Test("Synchronisation éteinte : aucune ligne d'état, même sans compte")
    func offShowsNothing() {
        #expect(Self.status(enabled: false) == nil)
        #expect(Self.status(enabled: false, account: .noAccount) == nil)
    }

    @Test("Allumée sans compte utilisable : le texte du compte")
    func enabledWithoutAccount() {
        #expect(Self.status(account: .noAccount) == "Aucun compte iCloud sur cet appareil.")
        #expect(Self.status(account: .temporarilyUnavailable)
            == "iCloud est indisponible pour le moment. Tes données restent sur cet appareil.")
    }

    @Test("Le compte prime sur une ancienne synchro réussie")
    func accountBeatsLastSync() {
        #expect(Self.status(account: .noAccount, lastSync: Self.date(26, 14, 2)) == "Aucun compte iCloud sur cet appareil.")
    }

    @Test("Synchronisation en cours")
    func syncing() {
        #expect(Self.status(syncing: true, lastSync: Self.date(26, 14, 2)) == "Synchronisation…")
    }

    @Test("Dernière synchro le jour même : « Synchronisé à 14:02 »")
    func syncedToday() {
        #expect(Self.status(lastSync: Self.date(26, 14, 2)) == "Synchronisé à 14:02")
    }

    @Test("Dernière synchro un autre jour : le jour est dit")
    func syncedAnotherDay() {
        #expect(Self.status(lastSync: Self.date(25, 9, 5)) == "Synchronisé le 25 novembre à 9:05")
    }

    @Test("Erreur de synchronisation : un message clair, sans détail technique")
    func failure() {
        let text = Self.status(lastSync: Self.date(26, 14, 2), hasError: true)
        #expect(text == "La synchronisation a rencontré un problème. Tes données restent sur cet appareil.")
    }

    @Test("Allumée, compte prêt, rien reçu ni envoyé encore")
    func waitingForFirstSync() {
        #expect(Self.status() == "En attente de la première synchronisation.")
    }

    // MARK: Erreurs d'un changement de réglage

    @Test("Compte indisponible à l'allumage : le texte du compte")
    func accountUnavailableMessage() {
        #expect(CloudSyncSectionPresentation.message(for: .accountUnavailable(.noAccount))
            == "Aucun compte iCloud sur cet appareil.")
        #expect(CloudSyncSectionPresentation.message(for: .accountUnavailable(.restricted))
            == "iCloud est limité sur cet appareil. Tes données restent sur cet appareil.")
    }

    @Test("Réouverture de la base ratée : dit que rien n'a bougé")
    func reopenFailedMessage() {
        let text = CloudSyncSectionPresentation.message(for: .reopenFailed("détail technique"))
        #expect(text.contains("Tes données n'ont pas bougé"))
        #expect(!text.contains("détail technique"))
    }

    @Test("Pas de conteneur : message, jamais vide")
    func unavailableMessage() {
        #expect(!CloudSyncSectionPresentation.message(for: .unavailable).isEmpty)
    }

    // MARK: Textes fixes (spec 2.3 §4)

    @Test("Textes de la spec : titre, détail, arrêt")
    func fixedTexts() {
        #expect(CloudSyncSectionPresentation.toggleTitle == "Synchroniser avec iCloud")
        #expect(CloudSyncSectionPresentation.toggleDetail
            == "Ton historique et tes favoris sur tes appareils connectés au même compte iCloud. Ils sont gardés dans ton iCloud, pas chez Triva.")
        #expect(CloudSyncSectionPresentation.stopConfirmationTitle == "Arrêter la synchronisation ?")
        #expect(CloudSyncSectionPresentation.stopConfirmationMessage
            == "Tes conversations restent sur cet appareil et dans ton iCloud.")
    }

    @Test("Aucun texte de la section ne contient d'emoji")
    func noEmoji() {
        let texts = [
            CloudSyncSectionPresentation.header,
            CloudSyncSectionPresentation.toggleTitle,
            CloudSyncSectionPresentation.toggleDetail,
            CloudSyncSectionPresentation.stopConfirmationTitle,
            CloudSyncSectionPresentation.stopConfirmationMessage,
            CloudSyncSectionPresentation.stopButton,
        ]
        for text in texts {
            #expect(!text.unicodeScalars.contains { $0.properties.isEmojiPresentation }, "« \(text) »")
        }
    }
}
