//
//  LocalDataEraseSection.swift
//  Triva
//
//  Created by ben podrojsky on 10/11/2026.
//

import SwiftUI

/// Section « Données » des Réglages : l'action « Tout effacer », avec
/// confirmation. Isolée de `SettingsView` (déjà longue) ; composants système
/// seulement, comme le reste de l'écran (DESIGN.md : pas de verre dans un `Form`).
///
/// La confirmation dit exactement ce qui part ET ce qui reste (les clés et le
/// moteur), parce que c'est la crainte évidente devant un bouton « Tout » :
/// la liste est la même que celle de `LocalDataEraser`.
///
/// Le résultat s'affiche dans le pied de section plutôt qu'en alerte : il reste
/// lisible après coup et ne demande aucun geste de plus. Un échec partiel est
/// dit tel quel (« pas pu tout effacer »), jamais présenté comme un succès.
struct LocalDataEraseSection: View {
    let eraser: LocalDataEraser

    @State private var isConfirming = false
    @State private var phase: Phase = .idle

    enum Phase: Equatable {
        case idle
        case erasing
        case done
        /// Les étapes qui n'ont pas pu être jouées : base, ou navigateur intégré muet (les caches, eux, l'ont été).
        case incomplete(failedSteps: [LocalDataEraseStep])
    }

    var body: some View {
        Section {
            Button(String(localized: "Tout effacer", comment: "Efface les conversations, les favoris et les caches de l'app, sur cet appareil seulement. Deux usages : bouton de la section Données des Réglages (une confirmation suit) et bouton destructif de la confirmation."), role: .destructive) {
                isConfirming = true
            }
            .disabled(phase == .erasing)
            .accessibilityIdentifier("settings.eraseAll")
            .confirmationDialog(
                Self.confirmationTitle(everywhere: everywhere),
                isPresented: $isConfirming,
                titleVisibility: .visible
            ) {
                Button(Self.confirmButtonTitle(everywhere: everywhere), role: .destructive) {
                    Task { await erase() }
                }
                Button(String(localized: "Annuler", comment: "Bouton qui abandonne l'action ou la confirmation en cours sans rien modifier : ajout d'une instance SearXNG à adresse locale, « Tout effacer », suppression d'un modèle d'IA local, d'une clé API, d'une conversation ou d'un favori, rétablissement de la liste d'instances par défaut, fermeture d'une feuille sans enregistrer, refus d'envoyer les questions à un fournisseur d'IA. Verbe à l'infinitif."), role: .cancel) {}
            } message: {
                Text(Self.confirmationText(everywhere: everywhere))
            }
        } header: {
            Text("Données", comment: "Titre de la section des Réglages qui contient le bouton « Tout effacer » : les données enregistrées par l'app (conversations, favoris).")
        } footer: {
            Text(Self.footerMessage(phase: phase, everywhere: everywhere))
        }
    }

    /// Synchronisation iCloud allumée : « Tout effacer » efface PARTOUT (chantier 2.3, décision de Ben du
    /// 2026-11-26). Lu à chaque affichage : `TrivaStorage` est observable.
    private var everywhere: Bool { eraser.erasesEverywhere }

    /// Exposé pour les tests : la promesse faite avant l'effacement.
    static let confirmationMessage = String(localized: "Tes conversations, tes favoris et les caches de recherche seront supprimés de cet appareil, sans retour possible. Le widget et Spotlight sont vidés aussi. Tes clés API, tes modèles locaux téléchargés et le choix de ton moteur IA ne changent pas.", comment: "Message de la confirmation « Tout effacer » quand l'effacement ne concerne que cet appareil. « Clés API » = clés personnelles des fournisseurs ; « moteur IA » = moteur d'IA choisi ; « caches » = copies temporaires de résultats de recherche.")

    /// Exposé pour les tests : le pied de section avant l'effacement.
    static let idleFooterMessage = String(localized: "Supprime les conversations, les favoris et les caches, ainsi que ce que Triva montre dans le widget et dans Spotlight. Les clés API, les modèles locaux téléchargés et le moteur choisi sont conservés.", comment: "Pied de la section Données quand rien n'est en cours : ce que « Tout effacer » supprime (cet appareil) et ce qu'il garde. « Moteur » = moteur d'IA.")

    // MARK: Portée « partout » (chantier 2.3, K3 : textes à valider par Ben)

    static func confirmationTitle(everywhere: Bool) -> String {
        everywhere
            ? String(localized: "Tout effacer sur tous tes appareils ?", comment: "Titre de la confirmation « Tout effacer » quand la synchronisation iCloud est active : l'effacement touche tous les appareils de l'utilisateur.")
            : String(localized: "Tout effacer ?", comment: "Titre de la confirmation « Tout effacer » quand l'effacement ne concerne que cet appareil.")
    }

    static func confirmButtonTitle(everywhere: Bool) -> String {
        everywhere
            ? String(localized: "Tout effacer partout", comment: "Bouton destructif de la confirmation quand la synchronisation iCloud est active : efface sur tous les appareils et dans iCloud.")
            : String(localized: "Tout effacer", comment: "Efface les conversations, les favoris et les caches de l'app, sur cet appareil seulement. Deux usages : bouton de la section Données des Réglages (une confirmation suit) et bouton destructif de la confirmation.")
    }

    /// Dit où ça part ET ce qui reste, comme la version locale : les clés, les modèles et le moteur ne changent pas.
    static func confirmationText(everywhere: Bool) -> String {
        guard everywhere else { return confirmationMessage }
        return String(localized: "Tes conversations et tes favoris seront supprimés ici, dans ton iCloud et sur tes autres appareils, sans retour possible. Les caches de recherche, le widget et Spotlight sont vidés aussi. Tes clés API, tes modèles locaux téléchargés et le choix de ton moteur IA ne changent pas.", comment: "Message de la confirmation « Tout effacer » quand la synchronisation iCloud est active : l'effacement part aussi dans iCloud et sur les autres appareils. « Clés API » = clés personnelles des fournisseurs ; « moteur IA » = moteur d'IA choisi.")
    }

    static func idleFooter(everywhere: Bool) -> String {
        guard everywhere else { return idleFooterMessage }
        return String(localized: "Supprime les conversations et les favoris sur tous tes appareils et dans ton iCloud, ainsi que les caches et ce que Triva montre dans le widget et dans Spotlight. Les clés API, les modèles locaux téléchargés et le moteur choisi sont conservés.", comment: "Pied de la section Données quand la synchronisation iCloud est active : ce que « Tout effacer » supprime sur tous les appareils et ce qu'il garde. « Moteur » = moteur d'IA.")
    }

    /// Exposé pour les tests : le pied de section de chaque phase.
    static func footerMessage(phase: Phase, everywhere: Bool) -> String {
        switch phase {
        case .idle:
            idleFooter(everywhere: everywhere)
        case .erasing:
            everywhere
                ? String(localized: "Effacement en cours… iCloud peut mettre quelques secondes à confirmer.", comment: "Pied de la section Données pendant l'effacement quand la synchronisation iCloud est active.")
                : String(localized: "Effacement en cours…", comment: "Pied de la section Données pendant l'effacement des données de cet appareil.")
        case .done:
            everywhere
                ? String(localized: "Tout a été effacé, ici et dans ton iCloud.", comment: "Pied de la section Données une fois l'effacement terminé, synchronisation iCloud active.")
                : String(localized: "Tout a été effacé.", comment: "Pied de la section Données une fois l'effacement de cet appareil terminé.")
        case .incomplete(let failedSteps):
            incompleteMessage(failedSteps: failedSteps)
        }
    }

    /// Dit ce qui n'a PAS été effacé, et ce qui l'a été. Les caches sont
    /// toujours vidés, même quand la base échoue (`LocalDataEraser`). Textes
    /// validés par Ben le 2026-11-18.
    static func incompleteMessage(failedSteps: [LocalDataEraseStep]) -> String {
        // Chaque phrase est une clé complète ; elles sont seulement mises bout à bout, séparées par une espace (pas de phrase coupée).
        let retry = String(localized: "Réessaie ; si cela se reproduit, redémarre l'app.", comment: "Fin du message d'un effacement incomplet : invite à réessayer, puis à redémarrer l'app.")
        let failedFavorites = failedSteps.contains(.favorites)
        let failedHistory = failedSteps.contains(.history)
        // Textes du 2026-11-24 et du 2026-11-25, validés par Ben le 2027-01-01 : ce qui n'a pas pu être effacé HORS de la base.
        var outside: [String] = []
        // Les phrases qui suivent ne citent pas les sites autorisés : dire d'abord que tout n'est pas parti.
        let prefix = failedSteps.contains(.trustedSites)
            ? [String(localized: "Triva n'a pas pu tout effacer.", comment: "Début d'un message d'effacement incomplet quand aucune étape précise n'est connue.")]
            : []
        if failedSteps.contains(.browser) {
            outside.append(String(localized: "Les données du navigateur intégré n'ont pas pu être effacées : Safari n'a pas répondu.", comment: "Phrase d'un effacement incomplet : le navigateur intégré à l'app (basé sur Safari) n'a pas répondu, ses données restent."))
        }
        if failedSteps.contains(.systemIntegrations) {
            outside.append(String(localized: "Ce que Triva avait partagé avec le widget ou Spotlight n'a pas pu être entièrement retiré.", comment: "Phrase d'un effacement incomplet : une partie de ce qui était publié dans le widget ou Spotlight reste."))
        }
        if failedSteps.contains(.iCloud) {
            outside.append(String(localized: "L'effacement a bien eu lieu sur cet appareil, mais iCloud ne l'a pas encore reçu. Il partira dès que la connexion revient.", comment: "Phrase d'un effacement incomplet : l'effacement n'est pas encore parti vers iCloud (pas de connexion) et sera envoyé plus tard."))
        }
        if failedSteps.contains(.attachmentCopies) {
            outside.append(String(localized: "Les copies temporaires de tes fichiers joints n'ont pas pu être toutes effacées.", comment: "Phrase d'un effacement incomplet : des copies temporaires de fichiers joints à des questions sont restées sur l'appareil."))
        }
        switch (failedHistory, failedFavorites) {
        case (true, true):
            let head = String(localized: "Tes conversations et tes favoris n'ont pas pu être effacés. Seuls les caches de recherche l'ont été.", comment: "Début d'un message d'effacement incomplet : ni les conversations ni les favoris n'ont été effacés, seuls les caches l'ont été.")
            return ([head] + outside + [retry]).joined(separator: " ")
        case (true, false):
            let head = String(localized: "Tes conversations n'ont pas pu être effacées ; tes favoris et les caches de recherche l'ont été.", comment: "Début d'un message d'effacement incomplet : les conversations restent, les favoris et les caches ont été effacés.")
            return (prefix + [head] + outside + [retry]).joined(separator: " ")
        case (false, true):
            let head = String(localized: "Tes favoris n'ont pas pu être effacés ; tes conversations et les caches de recherche l'ont été.", comment: "Début d'un message d'effacement incomplet : les favoris restent, les conversations et les caches ont été effacés.")
            return (prefix + [head] + outside + [retry]).joined(separator: " ")
        case (false, false):
            // Sites autorisés restés en base : « Le reste a été effacé » serait faux.
            if !outside.isEmpty, !failedSteps.contains(.trustedSites) {
                let rest = String(localized: "Le reste a été effacé.", comment: "Phrase d'un effacement incomplet, après la liste de ce qui n'a pas pu être effacé : tout le reste l'a été.")
                return (outside + [rest, retry]).joined(separator: " ")
            }
            let failure = String(localized: "Triva n'a pas pu tout effacer.", comment: "Début d'un message d'effacement incomplet quand aucune étape précise n'est connue.")
            return ([failure] + outside + [retry]).joined(separator: " ")
        }
    }

    private func erase() async {
        phase = .erasing
        do {
            try await eraser.eraseAll()
            phase = .done
        } catch {
            phase = .incomplete(failedSteps: error.failedSteps)
        }
    }
}
