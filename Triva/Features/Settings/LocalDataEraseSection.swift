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
            Button("Tout effacer", role: .destructive) {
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
                Button("Annuler", role: .cancel) {}
            } message: {
                Text(Self.confirmationText(everywhere: everywhere))
            }
        } header: {
            Text("Données")
        } footer: {
            Text(Self.footerMessage(phase: phase, everywhere: everywhere))
        }
    }

    /// Synchronisation iCloud allumée : « Tout effacer » efface PARTOUT (chantier 2.3, décision de Ben du
    /// 2026-11-26). Lu à chaque affichage : `TrivaStorage` est observable.
    private var everywhere: Bool { eraser.erasesEverywhere }

    /// Exposé pour les tests : la promesse faite avant l'effacement.
    static let confirmationMessage =
        "Tes conversations, tes favoris et les caches de recherche seront supprimés de cet appareil, "
        + "sans retour possible. Le widget et Spotlight sont vidés aussi. Tes clés API, tes modèles locaux téléchargés et le choix de ton moteur IA ne changent pas."

    /// Exposé pour les tests : le pied de section avant l'effacement.
    static let idleFooterMessage =
        "Supprime les conversations, les favoris et les caches, ainsi que ce que Triva montre dans le widget et dans Spotlight. Les clés API, les modèles locaux téléchargés et le moteur choisi sont conservés."

    // MARK: Portée « partout » (chantier 2.3, K3 : textes à valider par Ben)

    static func confirmationTitle(everywhere: Bool) -> String {
        everywhere ? "Tout effacer sur tous tes appareils ?" : "Tout effacer ?"
    }

    static func confirmButtonTitle(everywhere: Bool) -> String {
        everywhere ? "Tout effacer partout" : "Tout effacer"
    }

    /// Dit où ça part ET ce qui reste, comme la version locale : les clés, les modèles et le moteur ne changent pas.
    static func confirmationText(everywhere: Bool) -> String {
        guard everywhere else { return confirmationMessage }
        return "Tes conversations et tes favoris seront supprimés ici, dans ton iCloud et sur tes autres appareils, "
            + "sans retour possible. Les caches de recherche, le widget et Spotlight sont vidés aussi. "
            + "Tes clés API, tes modèles locaux téléchargés et le choix de ton moteur IA ne changent pas."
    }

    static func idleFooter(everywhere: Bool) -> String {
        guard everywhere else { return idleFooterMessage }
        return "Supprime les conversations et les favoris sur tous tes appareils et dans ton iCloud, ainsi que les caches et ce que Triva montre dans le widget et dans Spotlight. Les clés API, les modèles locaux téléchargés et le moteur choisi sont conservés."
    }

    /// Exposé pour les tests : le pied de section de chaque phase.
    static func footerMessage(phase: Phase, everywhere: Bool) -> String {
        switch phase {
        case .idle:
            idleFooter(everywhere: everywhere)
        case .erasing:
            everywhere
                ? "Effacement en cours… iCloud peut mettre quelques secondes à confirmer."
                : "Effacement en cours…"
        case .done:
            everywhere ? "Tout a été effacé, ici et dans ton iCloud." : "Tout a été effacé."
        case .incomplete(let failedSteps):
            incompleteMessage(failedSteps: failedSteps)
        }
    }

    /// Dit ce qui n'a PAS été effacé, et ce qui l'a été. Les caches sont
    /// toujours vidés, même quand la base échoue (`LocalDataEraser`). Textes
    /// validés par Ben le 2026-11-18.
    static func incompleteMessage(failedSteps: [LocalDataEraseStep]) -> String {
        let retry = " Réessaie ; si cela se reproduit, redémarre l'app."
        let failedFavorites = failedSteps.contains(.favorites)
        let failedHistory = failedSteps.contains(.history)
        // Textes à valider par Ben (2026-11-24 et 2026-11-25) : ce qui n'a pas pu être effacé HORS de la base.
        var outside: [String] = []
        if failedSteps.contains(.browser) {
            outside.append("Les données du navigateur intégré n'ont pas pu être effacées : Safari n'a pas répondu.")
        }
        if failedSteps.contains(.systemIntegrations) {
            outside.append("Ce que Triva avait partagé avec le widget ou Spotlight n'a pas pu être entièrement retiré.")
        }
        if failedSteps.contains(.iCloud) {
            outside.append("L'effacement a bien eu lieu sur cet appareil, mais iCloud ne l'a pas encore reçu. Il partira dès que la connexion revient.")
        }
        if failedSteps.contains(.attachmentCopies) {
            outside.append("Les copies temporaires de tes fichiers joints n'ont pas pu être toutes effacées.")
        }
        let extra = outside.map { " " + $0 }.joined()
        switch (failedHistory, failedFavorites) {
        case (true, true):
            return "Tes conversations et tes favoris n'ont pas pu être effacés. Seuls les caches de recherche l'ont été." + extra + retry
        case (true, false):
            return "Tes conversations n'ont pas pu être effacées ; tes favoris et les caches de recherche l'ont été." + extra + retry
        case (false, true):
            return "Tes favoris n'ont pas pu être effacés ; tes conversations et les caches de recherche l'ont été." + extra + retry
        case (false, false):
            if !outside.isEmpty {
                return outside.joined(separator: " ") + " Le reste a été effacé." + retry
            }
            return "Triva n'a pas pu tout effacer." + retry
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
