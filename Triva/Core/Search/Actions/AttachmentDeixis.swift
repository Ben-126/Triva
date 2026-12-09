//
//  AttachmentDeixis.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation

/// Reconnaît une question qui DÉSIGNE la pièce jointe sans nommer de sujet : « Qu'est-ce que c'est ? »,
/// « C'est quoi ça ? », « Décris cette photo », « What is this? », « ¿Qué es esto? », « Què és això? ».
///
/// Bug iPhone du 09/12 : photo d'un döner kebab jointe, question « Qu est ce que c est ? ». Le classifieur ne
/// sait pas qu'il y a une pièce jointe ; il classait la phrase en recherche web, Triva cherchait l'EXPRESSION
/// et expliquait sa traduction. Avec une pièce jointe, une telle question porte sur elle (`SearchRoute.resolve`,
/// règle 0, et `SearchOrchestrator.attachmentQuestionInstruction`).
///
/// Règle, volontairement fermée et prudente : TOUS les mots de la question appartiennent à un petit vocabulaire
/// de mots « vides » (interrogatifs, démonstratifs, verbes « décrire / identifier », noms génériques de pièce
/// jointe, formules de politesse) en FR / EN / ES / CA, au moins un est un déclencheur, et la question est courte.
/// Le moindre mot de sujet (« PDF » mis à part, voir `genericWords`, « photosynthèse », « chiffres », « 2025 »)
/// suffit à garder la recherche web : « Compare ce PDF avec les chiffres 2025 » cherche toujours. Un faux
/// négatif retombe sur le comportement d'avant ; un faux positif ne coûte que la recherche web d'une question
/// sans sujet, qui n'aurait rien trouvé d'utile.
nonisolated enum AttachmentDeixis {
    /// Au-delà, une question n'est plus une simple désignation.
    static let maxWordCount = 12

    /// Vrai si `query` désigne la pièce jointe sans nommer de sujet (voir le type).
    static func refersToAttachment(_ query: String) -> Bool {
        let words = normalizedWords(query)
        guard !words.isEmpty, words.count <= maxWordCount else { return false }
        guard words.allSatisfy({ triggerWords.contains($0) || genericWords.contains($0) }) else { return false }
        return words.contains { triggerWords.contains($0) }
    }

    /// Minuscules, sans accents, apostrophes (droite, typographique, U+02BC) et traits d'union changés en
    /// espaces, ponctuation retirée (dont « ¿ » et « ¡ »), découpe sur tout blanc (espace insécable compris).
    static func normalizedWords(_ query: String) -> [String] {
        let folded = query.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        let separated = String(folded.map { separatorCharacters.contains($0) ? " " : $0 })
        let kept = separated.unicodeScalars.filter { !CharacterSet.punctuationCharacters.union(.symbols).contains($0) }
        return String(String.UnicodeScalarView(kept))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
    }

    private static let separatorCharacters: Set<Character> = ["'", "\u{2019}", "\u{2018}", "\u{02BC}", "`", "-", "\u{2011}"]

    /// Mots qui font d'une question une désignation : interrogatifs et démonstratifs, verbes de description.
    private static let triggerWords = Set<String>([
        // Français
        "quoi", "qu", "que", "qui", "quel", "quelle", "ceci", "cela", "ca", "decris", "decrire", "decrivez",
        "identifie", "identifier", "identifiez", "explique", "expliquez", "represente", "montre",
        // Anglais
        "what", "whats", "who", "whos", "this", "that", "describe", "identify", "explain",
        // Espagnol
        "esto", "eso", "quien", "describe", "describeme", "identifica", "explica", "explicame",
        // Catalan
        "aixo", "allo", "descriu", "descriume",
    ])

    /// `Set(_:)` et non un littéral : plusieurs langues partagent des mots (« describe », « que », « la »), en double ici.
    /// Mots vides qui accompagnent une désignation sans y ajouter de sujet. AUCUN nom de sujet ici.
    private static let genericWords = Set<String>([
        // Français
        "est", "ce", "c", "s", "l", "d", "y", "a", "t", "il", "elle", "le", "la", "les", "de", "du", "des", "un", "une",
        "cette", "cet", "ces", "sur", "dans", "ici", "voici", "voila", "chose", "truc", "image", "photo", "capture",
        "fichier", "document", "piece", "jointe", "agit", "me", "moi", "tu", "vous", "peux", "pouvez", "plait", "svp",
        "stp", "merci", "donc", "alors", "ton", "avis", "selon", "toi",
        // Anglais
        "is", "it", "the", "a", "an", "in", "on", "here", "thing", "picture", "pic", "image", "photo", "file",
        "attachment", "does", "do", "show", "shows", "tell", "me", "about", "can", "could", "you", "please", "of",
        "am", "i", "looking", "at", "are", "these", "those",
        // Espagnol
        "que", "es", "esta", "este", "esa", "ese", "el", "la", "lo", "imagen", "foto", "archivo", "documento", "aqui",
        "hay", "en", "me", "puedes", "por", "favor", "cosa",
        // Catalan
        "es", "aquest", "aquesta", "aquell", "aquella", "imatge", "fitxer", "aqui", "hi", "ha", "em", "pots", "si",
        "us", "plau",
    ])
}
