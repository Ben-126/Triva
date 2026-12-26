//
//  ConversationDeixis.swift
//  Triva
//
//  Created by ben podrojsky on 26/12/2026.
//

import Foundation

/// Reconnaît une demande de RÉÉCRITURE qui porte sur la conversation elle-même : « Écris-moi ça du coup »,
/// « Traduis ta réponse en anglais », « Écris toute cette discussion ».
///
/// Vu sur l'iPhone de Ben (26/12/2026) : le classifieur d'Apple Intelligence envoyait ces messages en recherche web ;
/// face à des sources sans rapport, le rédacteur recopiait sa réponse précédente.
///
/// Règle fermée et prudente, comme `AttachmentDeixis` : il faut un verbe de réécriture, et SOIT la conversation est
/// nommée (« cette discussion », « ta réponse »), SOIT tous les mots sont vides avec un pronom (« ça », « le »). Un mot
/// qui demande de chercher ou de vérifier, ou une adresse, garde la recherche. Un faux négatif retombe sur le
/// classifieur, comme avant.
nonisolated enum ConversationDeixis {
    /// Au-delà, le message est trop riche pour cette règle.
    static let maxWordCount = 25

    static func asksToRewriteConversation(_ message: String) -> Bool {
        guard !message.contains("://") else { return false }
        let words = AttachmentDeixis.normalizedWords(message)
        guard words.count <= maxWordCount, !words.contains(where: researchWords.contains) else { return false }
        // « Crée ce texte » : le texte dont on vient de parler. Pas « Résume ce texte de loi », qui peut demander une recherche.
        if words.contains(where: creatingVerbs.contains), contains(anyOf: discussedTexts, in: words) { return true }
        guard words.contains(where: rewritingVerbs.contains) else { return false }
        if contains(anyOf: conversationNames, in: words) { return true }
        return words.contains(where: pronouns.contains)
            && words.allSatisfy { rewritingVerbs.contains($0) || pronouns.contains($0) || fillerWords.contains($0) }
    }

    /// Demande explicite de redire la même chose : une réponse identique est alors la bonne.
    static func asksToRepeat(_ message: String) -> Bool {
        AttachmentDeixis.normalizedWords(message).contains(where: repeatingVerbs.contains)
    }

    /// Demande de transformer un texte déjà écrit (traduire, résumer, reformuler…), et non d'en écrire un autre.
    static func asksToTransform(_ message: String) -> Bool {
        asksToRewriteConversation(message)
            && AttachmentDeixis.normalizedWords(message).contains(where: transformingVerbs.contains)
    }

    /// Demande de transformer la DERNIÈRE réponse seulement (« Traduis ta réponse », « Résume-le ») : le rédacteur
    /// n'a besoin que d'elle. « Résume notre conversation » ou « ta première réponse » demandent tout l'historique.
    static func asksToTransformLastAnswer(_ message: String) -> Bool {
        let words = AttachmentDeixis.normalizedWords(message)
        return asksToTransform(message) && !words.contains(where: widerScopeWords.contains)
    }

    static func asksToTranslate(_ message: String) -> Bool {
        AttachmentDeixis.normalizedWords(message).contains(where: translatingVerbs.contains)
    }

    private static func contains(anyOf names: [String], in words: [String]) -> Bool {
        let text = " " + words.joined(separator: " ") + " "
        return names.contains { text.contains(" \($0) ") }
    }

    // i18n: mots d'analyse (comparaison, jamais affichés), minuscules et sans accents : ne pas traduire

    private static let conversationNames = [
        "cette discussion", "cette conversation", "notre discussion", "notre conversation", "ta reponse", "tes reponses",
        "ta derniere reponse", "ton message", "ton dernier message", "ce que tu viens", "ce que tu as dit", "ce que tu as ecrit",
        "this conversation", "this discussion", "our conversation", "our discussion", "your answer", "your last answer",
        "your answers", "your message", "your reply", "what you said", "what you wrote",
        "esta conversacion", "nuestra conversacion", "tu respuesta", "tus respuestas", "tu ultima respuesta", "tu mensaje",
        "lo que has dicho", "lo que has escrito",
    ]

    private static let discussedTexts = [
        "ce texte", "ce message", "ce lien", "this text", "this message", "this link", "este texto", "este mensaje", "este enlace",
    ]

    private static let creatingVerbs = words("cree creer crees ecris ecrire ecrives redige create write crea crear escribe")

    private static let repeatingVerbs = words("""
    repete repeter repetes redis redire recopie recopier recopies copie copier repeat copy repite repetir copia
    """)

    private static let widerScopeWords = words("""
    discussion conversation conversacion reponses answers respuestas premiere first primera
    """)

    private static let translatingVerbs = words("traduis traduire traduises translate traduce traducir traducelo")

    private static let transformingVerbs = translatingVerbs.union(words("""
    reecris reecrire reecrives resume resumer resumes \
    reformule reformuler reformules raccourcis raccourcir simplifie simplifier \
    rewrite summarize summarise rephrase shorten simplify \
    reescribe resumelo resumir reformula acorta simplifica
    """))

    private static let rewritingVerbs = repeatingVerbs.union(transformingVerbs).union(words("""
    ecris ecrire ecrives redige rediger rediges transcris retranscris transcrire write escribe escribeme escribir
    """))

    private static let pronouns = words("ca cela ceci le la les it this that them lo eso esto")

    private static let fillerWords = words("""
    moi m me du coup donc alors ok et stp svp s il te plait merci en anglais francais espagnol allemand italien catalan \
    plus court courte simple simplement maintenant encore une fois tout toute je veux voudrais que tu peux pour texte \
    please in english french spanish german italian now again shorter simpler so then can you for \
    por favor ingles frances espanol aleman italiano ahora otra vez mas corto entonces puedes
    """)

    /// La réponse a besoin d'autre chose que la conversation.
    private static let researchWords = words("""
    cherche chercher recherche recherches rechercher verifie verifier source sources web internet actualite actualites \
    reddit forum article articles search look verify check online news busca buscar verifica fuente fuentes noticias
    """)

    private static func words(_ list: String) -> Set<String> {
        Set(list.split(whereSeparator: \.isWhitespace).map(String.init))
    }
}
