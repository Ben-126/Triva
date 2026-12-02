//
//  MacSettingsSection.swift
//  Triva
//
//  Chantier 2.2 (M7) : section des Réglages propre au Mac.
//

#if os(macOS)
import SwiftUI

/// Section « Mac » des Réglages : l'icône de la barre des menus, à la demande de l'utilisateur.
struct MacSettingsSection: View {
    @AppStorage(MenuBarItemPreference.defaultsKey) private var showsMenuBarItem = MenuBarItemPreference.defaultValue

    var body: some View {
        Section(String(localized: "Mac", comment: "Titre de la section des Réglages propre à l'app Mac. « Mac » est le nom de l'ordinateur d'Apple : ne pas traduire.")) {
            Toggle(isOn: $showsMenuBarItem) {
                Text("Afficher Triva dans la barre des menus", comment: "Interrupteur des Réglages sur Mac : montre l'icône de Triva dans la barre des menus (en haut de l'écran du Mac).")
            }
                .accessibilityIdentifier("settings.menuBarItem")
        }
    }
}
#endif
