//
//  TrivaAnswerEntity.swift
//  Triva
//
//  Chantier 2.1 (mission B) : la réponse que « Poser une question à Triva » rend à Raccourcis. Une entité
//  transitoire : elle n'est stockée nulle part, la conversation, elle, est dans l'historique de l'app.
//

import AppIntents
import Foundation

struct TrivaAnswerEntity: TransientAppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource("Réponse de Triva", comment: "Nom du type de résultat rendu par l'action « Poser une question à Triva » dans Raccourcis."))
    }

    @Property(title: LocalizedStringResource("Question", comment: "Nom commun (pas un verbe) : le texte posé à Triva. Trois usages : paramètre de l'action « Poser une question à Triva », premier mot lu par VoiceOver sur la bulle de la question de l'utilisateur, propriété d'une réponse de Triva dans Raccourcis."))
    var question: String

    @Property(title: LocalizedStringResource("Réponse", comment: "Propriété d'une réponse de Triva dans Raccourcis : le texte de la réponse. Nom commun."))
    var text: String

    @Property(title: LocalizedStringResource("Titres des sources", comment: "Propriété d'une réponse de Triva dans Raccourcis : la liste des titres des pages web consultées."))
    var sourceTitles: [String]

    @Property(title: LocalizedStringResource("Liens des sources", comment: "Propriété d'une réponse de Triva dans Raccourcis : la liste des adresses (liens) des pages web consultées."))
    var sourceLinks: [URL]

    init() {
        question = ""
        text = ""
        sourceTitles = []
        sourceLinks = []
    }

    init(_ answer: HeadlessAnswer) {
        question = answer.question
        text = answer.text
        sourceTitles = answer.sourceTitles
        sourceLinks = answer.sourceLinks
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: LocalizedStringResource(stringLiteral: question),
            subtitle: LocalizedStringResource(stringLiteral: AnswerPlainText.excerpt(of: text, limit: 80))
        )
    }
}
