//
//  TrivaStory.swift
//  Triva
//
//  « Pourquoi Triva existe ? » : la seule question à laquelle Triva répond sans IA, sans recherche et sans réseau,
//  avec le texte écrit par Ben (le même que sur le site, TrivaWeb `HISTOIRE`). Ce fichier est le SEUL qui décide :
//  quelle question le déclenche, et quelle réponse est ce texte.
//
//  Rien n'est ajouté aux données : la réponse se reconnaît à son texte exact, partout (bibliothèque, favoris,
//  Handoff, copie, voix), sans migration.
//

import Foundation

nonisolated enum TrivaStory {
    // Texte de Ben, au mot et aux espaces près (demande du 31/12), jamais traduit.
    static let paragraphs: [String] = [
        "Parce que j'en avais marre.",
        "Marre d'envoyer mes données chez OpenAI, Google ou bien d'autres, sans savoir ce qu'ils allaient en faire.",
        "Je suis un jeune dev passionné, alors j'ai fait l'app que je voulais utiliser. Elle cherche, elle lit, elle trie, elle répond, et elle montre ses sources. Pas de compte, pas de pub, pas de serveur au milieu. Et si tu veux quand même une grande IA, c'est toi qui le décides.",
        "Triva arrive plus tard\u{00A0}: il reste quelques fonctions à brancher. En attendant, tu peux regarder comment elle est faite, tout le code est public.",
        "Et non, pas de cookies à accepter.",
    ]
    static let answer = paragraphs.joined(separator: "\n\n")
    /// Affichée à la place de l'avertissement « généré par IA ».
    static let signature = "Écrit par Ben, pas par une IA."
    /// La réponse quand elle quitte l'app : la signature remplace la mention « générée par IA ».
    static let signedAnswer = answer + "\n\n" + signature

    /// `true` si ce texte (réponse affichée, enregistrée ou déjà signée) est celui de Ben, en entier.
    static func isAnswer(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == answer || trimmed == signedAnswer
    }

    /// `true` seulement si TOUTE la question est l'une des formes de la liste fermée. Une question accompagnée
    /// d'un fichier ou d'une image suit toujours le chemin normal. Au moindre doute : `false`.
    static func isQuestion(_ question: String, hasAttachments: Bool = false) -> Bool {
        guard !hasAttachments, let words = normalized(question) else { return false }
        return acceptedForms.contains(words)
    }

    /// Une question plus longue ne peut être aucune des formes : on ne la nettoie même pas.
    private static let longestQuestion = 120

    /// Minuscules sans accents ; apostrophes, traits d'union et virgules changés en espaces ; espaces réunis.
    /// `nil` si la question contient autre chose (chiffre, guillemet, deux-points, parenthèse, ponctuation de fin
    /// au milieu) : ce n'est alors plus la question seule.
    private static func normalized(_ question: String) -> String? {
        guard question.count <= longestQuestion else { return nil }
        var text = Substring(question.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "fr_FR")
        ))
        while let last = text.last, last.isWhitespace || "?!.…".contains(last) { text.removeLast() }
        var cleaned = ""
        for character in text {
            if character.isLetter {
                cleaned.append(character)
            } else if character.isWhitespace || "'’-‐‑,".contains(character) {
                cleaned.append(" ")
            } else {
                return nil
            }
        }
        return cleaned.split(separator: " ").joined(separator: " ")
    }

    /// La liste fermée, sous sa forme nettoyée. Un mot d'entrée simple est permis devant.
    private static let acceptedForms: Set<String> = {
        let openings = ["", "dis ", "dis moi ", "salut ", "bonjour ", "coucou ", "et ", "au fait "]
        return Set(openings.flatMap { opening in questionForms.map { opening + $0 } })
    }()

    private static let questionForms: [String] = {
        var forms: [String] = []
        for name in ["triva", "l app triva", "l application triva"] {
            forms += [
                "pourquoi \(name) existe",
                "pourquoi \(name) existe t elle",
                "pourquoi \(name) existe t il",
                "pourquoi existe \(name)",
                "pourquoi est ce que \(name) existe",
            ]
            for done in ["cree", "creee", "fait", "faite"] {
                forms += [
                    "pourquoi \(name) a ete \(done)",
                    "pourquoi \(name) a t elle ete \(done)",
                    "pourquoi \(name) a t il ete \(done)",
                    "pourquoi est ce que \(name) a ete \(done)",
                ]
            }
            for author in ["as tu", "tu as", "a t on", "avez vous", "est ce que tu as", "avoir"] {
                forms += ["pourquoi \(author) cree \(name)", "pourquoi \(author) fait \(name)"]
            }
        }
        return forms
    }()
}
