//
//  AdvancedSettingsView.swift
//  Triva
//
//  Created by ben podrojsky on 12/11/2026.
//

import SwiftUI

/// Page « Avancé » des Réglages (Réglages > Recherche > Avancé), poussée par une ligne à chevron
/// standard, comme Général > Informations dans les Réglages d'Apple (décision de Ben,
/// 2026-11-12). Avant, c'était un groupe repliable (`DisclosureGroup`) : un clic de plus pour
/// l'ouvrir, et une ligne de réglage glissée dans la section « Recherche ».
///
/// Elle porte la liste d'instances SearXNG et l'interrupteur du filtre adulte, dont la valeur dit d'un
/// coup d'œil si elle a été modifiée. Composants système (`Form`), comme les autres Réglages.
///
/// Poussée dans la pile des Réglages : pas de `NavigationStack` ici (une pile imbriquée dans une
/// autre donne une double barre et des liens cassés). Sur Mac comme sur iPad, c'est la même pile
/// que `SearchKeysView`.
struct AdvancedSettingsView: View {
    let instanceStore: CustomInstanceStore

    /// Filtre adulte des recherches (décision Q5, révisée le 2026-11-14) : activé par défaut.
    @AppStorage(SafeSearchPolicy.defaultsKey) private var safeSearchEnabled = SafeSearchPolicy.enabledByDefault

    /// Mise à jour automatique de la liste d'instances (mission C3, M13) : activée par défaut.
    @AppStorage(InstanceAutoUpdatePolicy.defaultsKey) private var autoUpdateInstances = InstanceAutoUpdatePolicy.enabledByDefault

    var body: some View {
        Form {
            Section {
                NavigationLink(value: SettingsRoute.searxngInstances) {
                    LabeledContent(
                        "Instances SearXNG",
                        value: instanceStore.isCustomized
                            ? String(localized: "Personnalisées", comment: "Valeur de la ligne « Instances SearXNG » quand l'utilisateur a modifié la liste des instances de recherche.")
                            : String(localized: "Par défaut", comment: "Instances SearXNG fournies avec l'app (par opposition à celles de l'utilisateur). Sert de titre de section et de valeur de la ligne « Instances SearXNG » quand la liste n'a pas été modifiée.")
                    )
                }
                .accessibilityIdentifier("settings.searxngInstances")
                Toggle(InstanceAutoUpdateText.toggle, isOn: $autoUpdateInstances)
                    .accessibilityIdentifier("settings.autoUpdateInstances")
            } footer: {
                // Validé par Ben le 2026-11-18 (texte légal)
                Text(InstanceAutoUpdateText.footer)
            }

            Section {
                Toggle(isOn: $safeSearchEnabled) {
                    Text("Filtrer les contenus pour adultes", comment: "Interrupteur des réglages avancés : masque les contenus pour adultes dans les recherches web (filtre « SafeSearch »).")
                }
                    .accessibilityIdentifier("settings.safeSearch")
            } footer: {
                // Validé par Ben le 2026-11-18 (texte légal)
                Text("Masque les résultats et images pour adultes dans les recherches.", comment: "LÉGAL — Explication sous l'interrupteur du filtre pour adultes : ce que le filtre fait.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text("Avancé", comment: "Réglages avancés de la recherche (instances SearXNG, filtre pour adultes). Sert de ligne des Réglages qui ouvre la page, et de titre de cette page. « Réglages » = les Réglages de Triva."))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#Preview("Avancé") {
    NavigationStack {
        AdvancedSettingsView(instanceStore: CustomInstanceStore())
    }
}
