//
//  ResponseModeAppEnum.swift
//  Triva
//
//  Chantier 2.1 (mission B) : le mode de réponse vu par Raccourcis et Siri (Rapide, Approfondie, Fiable).
//

import AppIntents
import Foundation

nonisolated enum ResponseModeAppEnum: String, AppEnum {
    case quick
    case deep
    case reliable

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource("Mode de réponse", comment: "Manière dont Triva répond : Rapide, Approfondie ou Fiable. Trois usages : nom du paramètre dans les Réglages, nom du sélecteur de la barre de saisie (titre de sa liste et libellé VoiceOver), nom du type de choix dans Raccourcis."))
    }

    /// Dictionnaire LITTÉRAL (l'outil de métadonnées d'App Intents refuse tout calcul) : les libellés sont ceux du
    /// sélecteur de l'app (`ResponseMode.title`), un test les compare.
    static var caseDisplayRepresentations: [ResponseModeAppEnum: DisplayRepresentation] {
        [
            .quick: DisplayRepresentation(title: LocalizedStringResource("Rapide", comment: "Nom d'un mode de réponse (sélecteur de mode) : réponse courte et rapide. Adjectif. Cité aussi dans le texte du bandeau hors connexion : garder la même traduction.")),
            .deep: DisplayRepresentation(title: LocalizedStringResource("Approfondie", comment: "Nom d'un mode de réponse (sélecteur de mode) : recherche plus longue et plus complète, réponse structurée. Adjectif féminin, accordé avec « réponse ».")),
            .reliable: DisplayRepresentation(title: LocalizedStringResource("Fiable", comment: "Nom d'un mode de réponse (sélecteur de mode) : réponse limitée aux sources les plus vérifiables. Adjectif. Cité aussi dans le texte du bandeau hors connexion : garder la même traduction.")),
        ]
    }

    init(_ mode: ResponseMode) {
        switch mode {
        case .quick: self = .quick
        case .deep: self = .deep
        case .reliable: self = .reliable
        }
    }

    var mode: ResponseMode {
        switch self {
        case .quick: .quick
        case .deep: .deep
        case .reliable: .reliable
        }
    }
}
