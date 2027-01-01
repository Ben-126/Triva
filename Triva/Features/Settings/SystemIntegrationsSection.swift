//
//  SystemIntegrationsSection.swift
//  Triva
//
//  Chantier 2.1 (mission F) : section « Intégrations » des Réglages : ce que Triva montre en dehors de l'app
//  (Spotlight, widget, activité en direct, Handoff) et le lien vers Raccourcis.
//
//  Composants système (`Form`, `Toggle`) comme le reste de l'écran (DESIGN.md : pas de verre dans un `Form`).
//  Les trois réglages sont des `UserDefaults` de l'app ; `SystemIntegrations` les observe et agit tout de suite
//  (index Spotlight vidé, instantané du widget effacé). Valeurs par défaut décidées par Ben le 2026-11-24 :
//  Spotlight allumé, activité en direct allumée, dernière question dans le widget ÉTEINTE.
//
//  Tous les textes de cette section sont validés par Ben le 2027-01-01.
//

import AppIntents
import SwiftUI

nonisolated enum SystemIntegrationsText {
    static let header = String(localized: "Intégrations", comment: "Titre de la section des Réglages sur ce que Triva montre en dehors de l'app (Spotlight, widget, activité en direct, Handoff, Raccourcis).")

    static let spotlightTitle = String(localized: "Historique dans Spotlight", comment: "Interrupteur des Réglages : publie les conversations dans la recherche Spotlight du système. Spotlight est le nom d'Apple.")
    static let spotlightDetail = String(localized: "Le titre et la date de tes conversations se retrouvent dans Spotlight. Jamais le texte des réponses.", comment: "Explication sous l'interrupteur Spotlight : seuls le titre et la date sont publiés, jamais les réponses.")

    static let widgetTitle = String(localized: "Dernière question dans le widget", comment: "Interrupteur des Réglages : le widget de l'écran d'accueil affiche le titre de la dernière conversation.")
    static let widgetDetail = String(localized: "Le widget affiche le titre de ta dernière conversation. Éteint, rien de ta question n'est partagé avec lui.", comment: "Explication sous l'interrupteur du widget. « Éteint » = interrupteur désactivé.")

    static let liveActivityTitle = String(localized: "Activité en direct pendant une recherche", comment: "Interrupteur des Réglages : affiche la progression de la recherche dans une Live Activity (écran verrouillé, Dynamic Island). « Activité en direct » = Live Activity d'Apple.")
    static let liveActivityDetail = String(localized: "Montre l'avancement de la recherche (réflexion, sources, rédaction) sur l'écran verrouillé, dans la Dynamic Island et, selon tes appareils, sur une montre, un Mac ou un écran CarPlay associés.", comment: "Explication sous l'interrupteur de l'activité en direct. Dynamic Island et CarPlay sont des noms d'Apple.")

    static let questionTitle = String(localized: "Afficher la question", comment: "Interrupteur des Réglages : montre le texte de la question dans l'activité en direct (Live Activity) de la recherche.")
    static let questionDetail = String(localized: "Allumé, ta question se lit dans l'activité sans déverrouiller l'appareil. Éteint, seule l'étape de la recherche s'affiche : aucune trace de ta question.", comment: "Explication sous l'interrupteur « Afficher la question ». « Allumé » / « Éteint » = interrupteur activé / désactivé ; « l'activité » = l'activité en direct (Live Activity).")

    // Chantier 2.3 (H1) : textes de la spec §4, validés par Ben le 2027-01-01.
    static let handoffTitle = String(localized: "Continuer sur mes autres appareils", comment: "Interrupteur des Réglages : active Handoff (continuité d'Apple) pour reprendre la conversation sur un autre appareil de l'utilisateur.")
    static let handoffDetail = String(localized: "Ta conversation en cours (questions, réponses et sources) peut être reprise sur ton Mac, ton iPhone ou ton iPad connectés au même compte iCloud (Handoff), ainsi que le texte que tu tapes. Rien n'est envoyé à Triva.", comment: "Explication sous l'interrupteur Handoff. Mac, iPhone, iPad, iCloud et Handoff sont des noms d'Apple ; Triva n'a aucun serveur.")

    static let footer = String(localized: "Éteindre Spotlight ou la dernière question du widget retire tout de suite ce que Triva avait publié. « Tout effacer » vide aussi le widget et Spotlight.", comment: "Pied de la section Intégrations des Réglages. « Tout effacer » = le bouton de la section Données (même traduction que ce bouton).")
}

struct SystemIntegrationsSection: View {
    @AppStorage private var spotlight: Bool
    @AppStorage private var widgetLastQuestion: Bool
    @AppStorage private var liveActivity: Bool
    @AppStorage private var liveActivityQuestion: Bool
    @AppStorage private var handoff: Bool

    /// - Parameter defaults: les réglages de l'app (`.standard`) ; une suite jetable dans les aperçus.
    init(defaults: UserDefaults = .standard) {
        _spotlight = AppStorage(
            wrappedValue: SystemIntegrationPreferences.spotlightDefault,
            SystemIntegrationPreferences.spotlightKey,
            store: defaults
        )
        _widgetLastQuestion = AppStorage(
            wrappedValue: SystemIntegrationPreferences.widgetLastQuestionDefault,
            SystemIntegrationPreferences.widgetLastQuestionKey,
            store: defaults
        )
        _liveActivity = AppStorage(
            wrappedValue: SystemIntegrationPreferences.liveActivityDefault,
            SystemIntegrationPreferences.liveActivityKey,
            store: defaults
        )
        _liveActivityQuestion = AppStorage(
            wrappedValue: SystemIntegrationPreferences.liveActivityQuestionDefault,
            SystemIntegrationPreferences.liveActivityQuestionKey,
            store: defaults
        )
        _handoff = AppStorage(
            wrappedValue: SystemIntegrationPreferences.handoffDefault,
            SystemIntegrationPreferences.handoffKey,
            store: defaults
        )
    }

    var body: some View {
        Section {
            toggleRow(
                SystemIntegrationsText.spotlightTitle,
                detail: SystemIntegrationsText.spotlightDetail,
                isOn: $spotlight,
                id: "settings.integrations.spotlight"
            )
            toggleRow(
                SystemIntegrationsText.widgetTitle,
                detail: SystemIntegrationsText.widgetDetail,
                isOn: $widgetLastQuestion,
                id: "settings.integrations.widget"
            )
            toggleRow(
                SystemIntegrationsText.handoffTitle,
                detail: SystemIntegrationsText.handoffDetail,
                isOn: $handoff,
                id: "settings.integrations.handoff"
            )
            #if os(iOS)
            // L'activité en direct n'existe pas sur Mac (ActivityKit).
            toggleRow(
                SystemIntegrationsText.liveActivityTitle,
                detail: SystemIntegrationsText.liveActivityDetail,
                isOn: $liveActivity,
                id: "settings.integrations.liveActivity"
            )
            toggleRow(
                SystemIntegrationsText.questionTitle,
                detail: SystemIntegrationsText.questionDetail,
                isOn: $liveActivityQuestion,
                id: "settings.integrations.liveActivityQuestion"
            )
            .disabled(!liveActivity)
            #endif
            #if os(iOS)
            // `ShortcutsLink` n'existe pas sur Mac (SDK 27.2, vérifié dans `_AppIntents_SwiftUI`).
            ShortcutsLink()
                .accessibilityIdentifier("settings.integrations.shortcuts")
            #endif
        } header: {
            Text(SystemIntegrationsText.header)
        } footer: {
            Text(SystemIntegrationsText.footer)
        }
    }

    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier(id)
    }
}

#Preview("Intégrations") {
    Form {
        SystemIntegrationsSection(defaults: UserDefaults(suiteName: "TrivaPreviews") ?? .standard)
    }
    .formStyle(.grouped)
}
