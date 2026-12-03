//
//  MediaRelevance.swift
//  Triva
//
//  Mission EF (essai réel de Ben, 01/12) : « dans la recherche des photos ou vidéos d'un sujet précis, vers la fin, des
//  résultats sans aucun rapport ». D'où ça vient : `SearXNGMediaSearcher` et les services d'images et de vidéos prenaient
//  les 10 premiers résultats valides (https, titre non vide) dans l'ordre du moteur. Or les moteurs d'images (Bing, Google)
//  et YouTube rendent des dizaines de résultats dont la QUEUE dérive vers des sujets voisins ou sans lien (« Tour de
//  France » pour « tour Eiffel », une recette pour une photo de monument).
//
//  La règle réutilise `LexicalRelevance` (la même logique que les sources de la recherche web : mots pleins de la
//  requête retrouvés dans le titre, l'extrait et l'adresse, accents, majuscules, pluriels et préfixes tolérés) et y ajoute
//  ce qui est propre aux médias :
//  - « photo », « image », « vidéo », « gif »… décrivent le FORMAT demandé, pas le sujet : écartés de la requête ;
//  - le NOM DU FICHIER de l'image compte (un titre pauvre, « Image 1 », mais « tour-eiffel-nuit.jpg ») ;
//  - le classement se fait AVANT la borne de 10 résultats : un bon résultat tardif passe devant du bruit en tête.
//
//  LA RÈGLE, PERMISSIVE COMME `LexicalRelevance` (un faux rejet coûte plus cher qu'un faux accord) :
//  - « fort » : le résultat reprend au moins la moitié des mots pleins (2 au moins, ou tous s'il y en a moins) ;
//  - assez de forts (3, `minimumStrongCount`) : seuls les forts restent, classés par mots repris, à égalité dans
//    l'ordre du moteur ;
//  - peu de forts : les « voisins » (au moins un mot repris) complètent derrière eux, pour ne pas vider la grille ;
//  - jamais un résultat sans AUCUN mot repris, sauf si aucun résultat n'en reprend un seul (titres dans une autre langue,
//    écriture non latine) : on ne sait pas juger, la liste reste telle quelle ;
//  - une requête sans mot plein (« montre-moi des photos ») : rien à juger, liste inchangée.
//
//  Hors connexion : cette logique est pure, elle ne touche ni au réseau ni à l'état ; les médias ne sont de toute façon
//  cherchés qu'avec SearXNG (`MediaSearchAction`), jamais hors ligne.
//

import Foundation

nonisolated enum MediaRelevance {
    /// Nombre de résultats « forts » à partir duquel les voisins (un seul mot repris) sont écartés.
    static let minimumStrongCount = 3

    /// Mots du FORMAT demandé et verbes de consigne propres aux médias, déjà normalisés (`LexicalRelevance.tokens`) :
    /// sans accents, au singulier.
    // i18n: mots d'analyse (comparaison, jamais affichés) : ne pas traduire
    static let formatWords: Set<String> = Set([
        "photo", "photograph", "photographie", "image", "picture", "pic", "video", "vid", "clip", "gif", "wallpaper",
        "fond", "ecran", "hd", "4k", "voir", "regarder", "regarde", "cherche", "chercher", "recherche", "rechercher",
        "affiche", "afficher", "visuel", "illustration",
        // Espagnol (W29)
        "foto", "fotos", "fotografia", "fotografias", "imagen", "imagenes", "videos", "fondo", "pantalla", "ver",
        "mirar", "mira", "busca", "buscar", "buscame", "muestra", "muestrame", "mostrar", "ilustracion",
    ].map { LexicalRelevance.tokens(of: $0).first ?? $0 })

    /// Les résultats de `results` qui parlent de `query`, classés ; voir la note de tête.
    static func ranked(_ results: [SearXNGSearchResult], for query: String) -> [SearXNGSearchResult] {
        guard !results.isEmpty else { return results }
        let relevance = LexicalRelevance(query: subject(of: query))
        guard !relevance.terms.isEmpty else { return results }

        let strongThreshold = max(relevance.requiredMatches, (relevance.terms.count + 1) / 2)
        let scored = results.enumerated().map { index, result in
            (index: index, result: result, count: relevance.matchCount(in: judged(result)))
        }
        let byRelevance: (ScoredResult, ScoredResult) -> Bool = { $0.count != $1.count ? $0.count > $1.count : $0.index < $1.index }

        let strong = scored.filter { $0.count >= strongThreshold }.sorted(by: byRelevance)
        if strong.count >= minimumStrongCount { return strong.map(\.result) }
        let neighbours = scored.filter { $0.count > 0 && $0.count < strongThreshold }.sorted(by: byRelevance)
        let kept = strong + neighbours
        return kept.isEmpty ? results : kept.map(\.result)
    }

    private typealias ScoredResult = (index: Int, result: SearXNGSearchResult, count: Int)

    /// La requête sans les mots du format demandé (« photos tour Eiffel nuit » -> « tour Eiffel nuit »).
    private static func subject(of query: String) -> String {
        query.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { word in
                guard let token = LexicalRelevance.tokens(of: word).first else { return false }
                return !formatWords.contains(token)
            }
            .joined(separator: " ")
    }

    /// Le résultat tel qu'il est jugé : l'extrait y reçoit le nom du fichier de l'image (chemin seul, jamais le domaine :
    /// un nom de serveur ne dit rien du sujet).
    private static func judged(_ result: SearXNGSearchResult) -> SearXNGSearchResult {
        guard let imgSrc = result.imgSrc, let path = URL(string: imgSrc)?.path, !path.isEmpty else { return result }
        return SearXNGSearchResult(
            title: result.title, url: result.url,
            content: [result.content, path].compactMap { $0 }.joined(separator: " "),
            imgSrc: result.imgSrc, thumbnailSrc: result.thumbnailSrc, thumbnail: result.thumbnail,
            author: result.author, iframeSrc: result.iframeSrc
        )
    }
}
