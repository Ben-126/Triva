//
//  CloudSyncSectionModelTests.swift
//  TrivaTests
//
//  Chantier 2.3, K3 : le modèle de la section iCloud. Un faux contrôleur : aucun CloudKit, aucune base.
//

import Testing
import Foundation
@testable import Triva

@MainActor
private final class FakeController: CloudSyncControlling {
    var userWantsSync: Bool
    var accountState: CloudAccountState
    var failure: CloudSyncController.ChangeError?
    private(set) var requests: [Bool] = []

    init(wants: Bool = false, account: CloudAccountState = .available, failure: CloudSyncController.ChangeError? = nil) {
        userWantsSync = wants
        accountState = account
        self.failure = failure
    }

    func setSyncEnabled(_ enabled: Bool) async throws(CloudSyncController.ChangeError) {
        requests.append(enabled)
        if let failure { throw failure }
        userWantsSync = enabled
    }
}

@MainActor
@Suite("Section iCloud : modèle")
struct CloudSyncSectionModelTests {
    private func makeModel(_ controller: FakeController) -> CloudSyncSectionModel {
        CloudSyncSectionModel(controller: controller, monitor: CloudSyncEventMonitor(center: NotificationCenter()))
    }

    @Test("Le modèle reprend le souhait enregistré")
    func startsFromThePreference() {
        #expect(makeModel(FakeController(wants: true)).isEnabled)
        #expect(!makeModel(FakeController(wants: false)).isEnabled)
    }

    @Test("Allumer réussi : le réglage passe à allumé, aucun message d'erreur")
    func enablingSucceeds() async {
        let controller = FakeController()
        let model = makeModel(controller)
        await model.setEnabled(true)
        #expect(model.isEnabled)
        #expect(model.failureMessage == nil)
        #expect(!model.isChanging)
        #expect(controller.requests == [true])
    }

    @Test("Allumer sans compte : reste éteint, avec le texte du compte")
    func enablingWithoutAccountFails() async {
        let controller = FakeController(account: .noAccount, failure: .accountUnavailable(.noAccount))
        let model = makeModel(controller)
        await model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(model.failureMessage == "Aucun compte iCloud sur cet appareil.")
        #expect(!model.isChanging)
    }

    @Test("Réouverture ratée : l'ancien réglage est gardé, message clair")
    func reopenFailureKeepsThePreviousValue() async {
        let controller = FakeController(wants: true, failure: .reopenFailed("panne"))
        let model = makeModel(controller)
        await model.setEnabled(false)
        #expect(model.isEnabled)
        #expect(model.failureMessage?.contains("Tes données n'ont pas bougé") == true)
    }

    @Test("Arrêter : demande l'arrêt au contrôleur, sans rien supprimer (la copie iCloud reste)")
    func stopping() async {
        let controller = FakeController(wants: true)
        let model = makeModel(controller)
        await model.setEnabled(false)
        #expect(!model.isEnabled)
        #expect(controller.requests == [false])
    }

    @Test("Une nouvelle tentative efface l'ancien message d'erreur")
    func retryClearsTheMessage() async {
        let controller = FakeController(account: .noAccount, failure: .accountUnavailable(.noAccount))
        let model = makeModel(controller)
        await model.setEnabled(true)
        #expect(model.failureMessage != nil)
        controller.failure = nil
        controller.accountState = .available
        await model.setEnabled(true)
        #expect(model.failureMessage == nil)
        #expect(model.isEnabled)
    }

    @Test("Ligne d'état : suit le compte du contrôleur et le moniteur")
    func statusLineFollowsTheController() {
        let controller = FakeController(wants: true, account: .noAccount)
        let model = makeModel(controller)
        #expect(model.statusText == "Aucun compte iCloud sur cet appareil.")
        controller.accountState = .available
        #expect(model.statusText == "En attente de la première synchronisation.")
    }

    @Test("Le message d'échec passe avant la ligne d'état")
    func failureMessageBeatsStatus() async {
        let controller = FakeController(account: .restricted, failure: .accountUnavailable(.restricted))
        let model = makeModel(controller)
        await model.setEnabled(true)
        #expect(model.footerText == model.failureMessage)
    }
}
