//
//  EraseEverywhereWordingTests.swift
//  TrivaTests
//
//  Chantier 2.3, K3 : « Tout effacer » avec la synchronisation iCloud allumée efface PARTOUT (décision de Ben,
//  2026-11-26). La confirmation doit le dire clairement ; synchro éteinte, les textes d'avant ne changent pas.
//

import Testing
import Foundation
import SwiftData
@testable import Triva

private struct NothingToDelete: AllDeleting {
    func deleteAll() throws {}
}

@MainActor
private func makeEraser(mode: CloudSyncMode?) -> LocalDataEraser {
    let storage = mode.map {
        TrivaStorage(
            modeOpener: { _ in try TrivaModelContainer.makeInMemory() },
            initialMode: $0,
            retryDelaysMilliseconds: [],
            pause: { _ in }
        )
    }
    return LocalDataEraser(
        chatHistory: NothingToDelete(),
        favorites: NothingToDelete(),
        discoverCache: DiscoverNoCache(),
        urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
        storage: storage,
        clearBrowserData: { .completed }
    )
}

@MainActor
@Suite("Tout effacer : confirmation selon la portée")
struct EraseEverywhereWordingTests {
    @Test("Le gardien dit « partout » seulement quand la synchro iCloud est allumée")
    func erasesEverywhereFollowsTheMode() {
        #expect(makeEraser(mode: .iCloud(containerID: "iCloud.test")).erasesEverywhere)
        #expect(!makeEraser(mode: .localOnly).erasesEverywhere)
        #expect(!makeEraser(mode: nil).erasesEverywhere)
    }

    @Test("Synchro éteinte : titre, message et bouton d'avant, inchangés")
    func localWordingUnchanged() {
        #expect(LocalDataEraseSection.confirmationTitle(everywhere: false) == "Tout effacer ?")
        #expect(LocalDataEraseSection.confirmationText(everywhere: false) == LocalDataEraseSection.confirmationMessage)
        #expect(LocalDataEraseSection.confirmButtonTitle(everywhere: false) == "Tout effacer")
        #expect(LocalDataEraseSection.idleFooter(everywhere: false) == LocalDataEraseSection.idleFooterMessage)
    }

    @Test("Synchro allumée : le titre et le bouton disent « partout »")
    func everywhereTitleAndButton() {
        #expect(LocalDataEraseSection.confirmationTitle(everywhere: true) == "Tout effacer sur tous tes appareils ?")
        #expect(LocalDataEraseSection.confirmButtonTitle(everywhere: true) == "Tout effacer partout")
    }

    @Test("Synchro allumée : le message dit où ça part ET ce qui reste")
    func everywhereMessage() {
        let message = LocalDataEraseSection.confirmationText(everywhere: true)
        #expect(message.contains("ici, dans ton iCloud et sur tes autres appareils"))
        #expect(message.contains("sans retour possible"))
        #expect(message.contains("Spotlight"))
        // Ce qui reste : la même promesse que la version locale.
        #expect(message.contains("Tes clés API, tes modèles locaux téléchargés et le choix de ton moteur IA ne changent pas."))
    }

    @Test("Pied de section pendant l'effacement et après, selon la portée")
    func footers() {
        #expect(LocalDataEraseSection.footerMessage(phase: .erasing, everywhere: false) == "Effacement en cours…")
        #expect(LocalDataEraseSection.footerMessage(phase: .erasing, everywhere: true)
            == "Effacement en cours… iCloud peut mettre quelques secondes à confirmer.")
        #expect(LocalDataEraseSection.footerMessage(phase: .done, everywhere: false) == "Tout a été effacé.")
        #expect(LocalDataEraseSection.footerMessage(phase: .done, everywhere: true) == "Tout a été effacé, ici et dans ton iCloud.")
        #expect(LocalDataEraseSection.footerMessage(phase: .idle, everywhere: true).contains("tous tes appareils"))
    }

    @Test("Un échec dit toujours la même chose, quelle que soit la portée")
    func incompleteIsTheSame() {
        let steps: [LocalDataEraseStep] = [.iCloud]
        #expect(LocalDataEraseSection.footerMessage(phase: .incomplete(failedSteps: steps), everywhere: true)
            == LocalDataEraseSection.incompleteMessage(failedSteps: steps))
    }
}
