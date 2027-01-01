//
//  VoiceSettingsSection.swift
//  Triva
//
//  Chantier 2.7 (mission D) : section « Voix » des Réglages, juste après « Intégrations ». Un seul réglage :
//  lire toute seule la réponse à une question DICTÉE (éteint par défaut, choix de Ben). Pas de choix de voix ni
//  de débit : c'est le système qui décide (spec §4.4).
//
//  Composants système (`Form`, `Toggle`), pas de verre, comme le reste de l'écran. Le réglage est le même que
//  `VoicePreferences` (même clé, même défaut) : `AutoReadPolicy` le lit par là.
//
//  Tous les textes sont validés par Ben le 2027-01-01.
//

import SwiftUI

nonisolated enum VoiceSettingsText {
    static let header = String(localized: "Voix", comment: "Nom commun. Deux usages : mode de saisie d'une nouvelle question (on dicte à la voix) et titre de la section des Réglages sur la dictée de la question et la lecture à voix haute des réponses.")

    static let autoReadTitle = String(localized: "Lire les réponses aux questions dictées", comment: "Interrupteur des Réglages : lire automatiquement la réponse à voix haute quand la question a été dictée.")
    static let autoReadDetail = String(localized: "La réponse n'est lue que si tu as dicté ta question, et jamais quand VoiceOver est actif.", comment: "Explication sous l'interrupteur de lecture automatique des réponses. VoiceOver est le lecteur d'écran d'Apple (nom officiel).")

    /// La phrase sur la dictée ne dit PAS qu'elle se fait « sur ton appareil » : l'essai en mode Avion (spec §7) n'est
    /// pas fait. À compléter après cet essai (spec §4.4 : « La dictée et la lecture se font sur ton appareil »).
    static let footer = String(localized: "La dictée écrit ta question dans la barre de saisie sans l'envoyer. La lecture se fait sur ton appareil, avec la voix choisie dans les réglages de ton appareil.", comment: "Pied de la section Voix des Réglages. « Les réglages de ton appareil » = l'app Réglages (ou Réglages Système sur Mac) du système, pas ceux de Triva.")

    static let autoReadStorageKey = VoicePreferences.autoReadKey
    static let autoReadDefault = VoicePreferences.autoReadDefault
    static let autoReadIdentifier = "settings.voice.autoRead"
}

nonisolated enum VoiceSettingsPresentation {
    /// Tant que la dictée n'est pas proposée (`TrivaFeatureFlags.voiceInput`, mission E), ce réglage ne ferait
    /// rien : la section reste cachée plutôt que de montrer un interrupteur sans effet.
    static func isVisible(voiceInputOffered: Bool) -> Bool {
        voiceInputOffered
    }
}

struct VoiceSettingsSection: View {
    @AppStorage private var autoRead: Bool

    /// - Parameter defaults: les réglages de l'app (`.standard`) ; une suite jetable dans les aperçus.
    init(defaults: UserDefaults = .standard) {
        _autoRead = AppStorage(
            wrappedValue: VoiceSettingsText.autoReadDefault,
            VoiceSettingsText.autoReadStorageKey,
            store: defaults
        )
    }

    var body: some View {
        Section {
            Toggle(isOn: $autoRead) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(VoiceSettingsText.autoReadTitle)
                    Text(VoiceSettingsText.autoReadDetail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityIdentifier(VoiceSettingsText.autoReadIdentifier)
        } header: {
            Text(VoiceSettingsText.header)
        } footer: {
            Text(VoiceSettingsText.footer)
        }
    }
}

#Preview("Voix") {
    Form {
        VoiceSettingsSection(defaults: UserDefaults(suiteName: "TrivaPreviews") ?? .standard)
    }
    .formStyle(.grouped)
}
