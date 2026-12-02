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
        TypeDisplayRepresentation(name: LocalizedStringResource("Mode de réponse", comment: "Nom du type de choix « mode de réponse » dans Raccourcis : Rapide, Approfondie ou Fiable."))
    }

    /// Dictionnaire LITTÉRAL (l'outil de métadonnées d'App Intents refuse tout calcul) : les libellés sont ceux du
    /// sélecteur de l'app (`ResponseMode.title`), un test les compare.
    static var caseDisplayRepresentations: [ResponseModeAppEnum: DisplayRepresentation] {
        [
            .quick: DisplayRepresentation(title: LocalizedStringResource("Rapide", comment: "Mode de réponse : réponse courte et rapide. Adjectif.")),
            .deep: DisplayRepresentation(title: LocalizedStringResource("Approfondie", comment: "Mode de réponse : recherche plus longue et plus complète. Adjectif féminin, accordé avec « réponse ».")),
            .reliable: DisplayRepresentation(title: LocalizedStringResource("Fiable", comment: "Mode de réponse : réponse appuyée sur des sources vérifiées. Adjectif.")),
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
