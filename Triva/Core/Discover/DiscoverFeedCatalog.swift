//
//  DiscoverFeedCatalog.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import Foundation

/// Les flux de Découvrir, par sujet et par langue (relevé du 2026-11-11).
///
/// ## Pourquoi si peu de flux
/// Sur une quarantaine de flux publics testés, une dizaine répond correctement, et très
/// peu de leurs éditeurs autorisent la reprise. Ce qui a été écarté, et pourquoi :
/// - réservé à un usage personnel ou non commercial : Le Monde, The Guardian, TechCrunch,
///   Wired, Ars Technica (Condé Nast), The Verge (Vox), NPR, Radio-Canada, BBC, MarketWatch
///   (Dow Jones), The Art Newspaper ;
/// - rediffusion ou collecte automatisée interdite : Beaux Arts, Connaissance des Arts,
///   Télérama, franceinfo, AlloCiné, Hyperallergic ;
/// - conditions muettes ou contradictoires : Maxifoot, ÉcranLarge, France 24, RFI, RTBF ;
/// - flux fermés ou introuvables : Les Échos (403), La Tribune, Capital, Eurosport, Première.
///
/// ## Sport en français
/// Aucun flux français de sport ne remplit la règle d'entrée. Le sujet Sport reprend donc
/// ESPN (en anglais) pour un appareil en français, et la vue le dit (voir
/// `DiscoverTopicDefinition.usesOtherLanguage(than:)`). Ben garde ESPN en repli (11/11).
/// Seconde recherche (2026-11-11, une trentaine de flux sport français testés) : aucun
/// n'autorise la reprise. Écartés pour clause : BFMTV/RMC Sport (« usage personnel, privé et
/// non commercial »), Le Parisien (flux « dans le cadre d'un usage personnel, privé, non
/// collectif et non commercial »), Le Figaro (« Il en est de même des flux RSS »), 20 Minutes,
/// Rugbyrama, Sports.fr, Basket-Infos, Foot Mercato (reprise interdite sans autorisation).
/// L'Équipe, Ouest-France, RFI et France 24 : conditions inaccessibles (403), non retenus.
/// The Conversation France n'a pas de rubrique sport.
///
/// ## Espagnol (relevés du 2026-12-03, missions DISC et DISC2)
/// Même règle d'entrée, même méthode : chaque flux lu et mesuré (réponse 200, XML valide, articles
/// des derniers jours, langue vérifiée). Retenus : The Conversation España (CC BY-ND), ESPN Deportes
/// (mêmes règles RSS qu'ESPN), Billboard Español (Penske Media, mêmes règles que Variety) et elDiario.es (CC BY-NC 4.0 : Triva étant gratuite, sans publicité ni abonnement,
/// l'usage n'est pas commercial ; sources marquées `isNonCommercialLicence`, à retirer si l'app
/// devenait payante). Agencia SINC (CC BY 4.0) retirée le 2026-12-08 par Ben (flux de 2,7 Mo pour
/// 5 articles récents). Écartés, avec la raison : Xataka et Genbeta (Webedia : aucune clause de reprise),
/// Hipertextual et MuyComputer (conditions muettes), Infobae (reproduction interdite), Maldita.es (IA
/// exclue), Europa Press et La Vanguardia (usage personnel, IA exclue), 20minutos / Computer Hoy et
/// Mundo Deportivo (reproduction, minería de textos et IA réservées), Euronews (« usage personnel,
/// non commercial » seulement), BBC Mundo (BBC), DW (conditions introuvables), RTVE (flux gelés depuis
/// 2022), Rolling Stone en Español (403 sans navigateur), Variety Latino et Noticias ONU (flux vides),
/// La Marea (CC BY-SA mais généraliste, usage par une IA interdit), Global Voices (aucun flux par sujet).
/// Le sport espagnol n'a qu'un média (ESPN Deportes, deux flux) : aucun autre ne l'autorise.
///
/// ## Repli
/// Une langue sans flux pour un sujet prend les flux anglais (`fallbackLanguage(for:)`), comme le
/// système pour une langue qu'il ne gère pas. Aujourd'hui seul le sport en français en a besoin.
///
/// ## Usage par une IA
/// Numerama et Frandroid (Humanoid) interdisent l'usage de leurs articles par une IA pour générer
/// du contenu : `FeedSource.allowsAIUse == false`, et l'interface ne propose aucune action IA dessus.
/// Même choix, par prudence, pour Penske Media et ESPN / ESPN Deportes (décision de Ben, 2026-12-09) :
/// leurs conditions visent aussi l'usage de leurs contenus par une IA (rapport légal L1, E2 et E3).
nonisolated enum DiscoverFeedCatalog {
    private static func url(_ string: String) -> URL {
        // Adresses écrites dans ce fichier : un test (`DiscoverFeedCatalogTests`) vérifie
        // qu'elles sont toutes valides, en https.
        URL(string: string) ?? URL(filePath: "/")
    }

    // MARK: Éditeurs

    /// « Les flux RSS de Numerama peuvent être reproduits librement » (mentions légales), image
    /// du flux comprise : le flux ne la déclare plus que dans le corps HTML (`usesBodyImage`),
    /// mais l'utilisation de ses articles par une IA pour générer du contenu est interdite
    /// sans autorisation : `allowsAIUse: false`, donc aucune action IA sur ces articles.
    private static func numerama(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "numerama-\(id)", name: "Numerama",
            url: url("https://www.numerama.com/\(path)feed/"),
            termsURL: url("https://www.numerama.com/mentions-legales/"),
            allowsAIUse: false,
            usesBodyImage: true
        )
    }

    /// « Les flux RSS de Frandroid peuvent être reproduits librement » (mentions légales), image
    /// du flux comprise (`usesBodyImage`, comme Numerama). Même éditeur que Numerama (Humanoid) et
    /// même clause, relevée le 2026-12-09 : toute utilisation des articles par une IA « en vue de
    /// générer du contenu dans le cadre de requêtes formulées par leurs utilisateurs » est interdite
    /// sans autorisation écrite : `allowsAIUse: false`, donc aucune action IA sur ces articles.
    static let frandroid = FeedSource(
        id: "frandroid", name: "Frandroid",
        url: url("https://www.frandroid.com/feed"),
        termsURL: url("https://www.frandroid.com/mentions-legales"),
        allowsAIUse: false,
        usesBodyImage: true
    )

    /// Licence Creative Commons Attribution / Pas de modification : reprise libre en citant
    /// l'auteur et le site, sans modifier le texte. Seul `summary` est utilisé, pas les images.
    private static func conversation(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "conversation-\(id)", name: "The Conversation",
            url: url("https://theconversation.com/\(path)/articles.atom"),
            termsURL: url("https://theconversation.com/fr/republishing-guidelines"),
            usesThumbnails: false
        )
    }

    /// Édition espagnole de The Conversation : même licence (CC BY-ND, « Normas de republicación »),
    /// mêmes limites (extrait du flux seulement, aucune image).
    private static func conversationES(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "conversation-\(id)", name: "The Conversation",
            url: url("https://theconversation.com/es/\(path)/articles.atom"),
            termsURL: url("https://theconversation.com/es/republishing-guidelines"),
            usesThumbnails: false,
            expectedLanguage: .spanish
        )
    }

    /// Règles de reprise des flux d'ESPN : afficher uniquement le contenu fourni, lier vers
    /// l'article, indiquer qu'il vient d'ESPN, aucune publicité, aucune modification. Les conditions
    /// de Disney visent aussi l'usage par une IA (« prompting ») : `allowsAIUse: false`, donc aucune
    /// action IA sur ces articles (décision de Ben, 2026-12-09).
    private static func espn(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "espn-\(id)", name: "ESPN",
            url: url("https://www.espn.com/espn/rss/\(path)"),
            termsURL: url("https://www.espn.com/espn/news/story?page=rssinfo"),
            allowsAIUse: false
        )
    }

    /// Même règles que `espn(_:path:)`, sur le site espagnol d'ESPN : les flux d'ESPN Deportes
    /// sont publiés par ESPN Inc., sous les mêmes conditions de reprise (page « rssinfo »), donc aussi
    /// sans action IA (`allowsAIUse: false`, comme `espn(_:path:)`).
    private static func espnDeportes(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "espn-deportes-\(id)", name: "ESPN Deportes",
            url: url("https://espndeportes.espn.com/espn/rss/\(path)"),
            termsURL: url("https://www.espn.com/espn/news/story?page=rssinfo"),
            allowsAIUse: false
        )
    }

    /// Nombre maximal de caractères de l'extrait d'elDiario.es, dont le flux contient l'article entier.
    static let elDiarioSummaryLimit = 300

    /// elDiario.es : « los contenidos publicados pasan a formar parte de una licencia "creative
    /// commons atribución-no comercial" » (aviso legal, § 3.2) ; le pied de page renvoie à CC BY-NC 4.0.
    /// Triva étant gratuite, sans publicité ni abonnement, l'usage n'est pas commercial : la source
    /// est marquée `isNonCommercialLicence`, à retirer si l'app devenait payante. Le flux met
    /// l'article ENTIER dans `description` : extrait limité (`elDiarioSummaryLimit`). Aucune image :
    /// l'aviso legal ne dit rien des photos d'agence (`usesThumbnails: false`, comme The Conversation).
    private static func eldiario(_ id: String, path: String) -> FeedSource {
        FeedSource(
            id: "eldiario-\(id)", name: "elDiario.es",
            url: url("https://www.eldiario.es/rss/\(path)/"),
            termsURL: url("https://www.eldiario.es/aviso-legal-eldiario-es/"),
            usesThumbnails: false,
            isNonCommercialLicence: true,
            summaryLimit: elDiarioSummaryLimit
        )
    }

    /// Penske Media (Variety, Deadline, The Hollywood Reporter, ARTnews), conditions
    /// d'utilisation §19 « Content Feeds » : flux à reprendre tels quels, avec un lien direct
    /// vers l'article complet et la mention du média. Aucune image (`usesThumbnails: false`) :
    /// le § 14 interdit d'afficher leurs images hors de leurs sites (décision de Ben, 2026-12-08).
    /// Leurs conditions (§ 9, « artificial intelligence ») visent aussi l'usage par une IA :
    /// `allowsAIUse: false`, donc aucune action IA sur ces articles (décision de Ben, 2026-12-09).
    private static func pmc(_ id: String, name: String, feed: String) -> FeedSource {
        FeedSource(
            id: id, name: name,
            url: url(feed),
            termsURL: url("https://pmc.com/terms-of-use"),
            usesThumbnails: false,
            allowsAIUse: false
        )
    }

    // MARK: Par sujet et par langue

    static func sources(for topic: DiscoverTopic, language: DiscoverLanguage) -> [FeedSource] {
        switch (topic, language) {
        case (.tech, .french):
            [numerama("tech", path: "tech/"), frandroid, conversation("fr-tech", path: "fr/technologie")]
        case (.tech, .english):
            [conversation("us-tech", path: "us/technology")]
        case (.finance, .french):
            [conversation("fr-finance", path: "fr/economie")]
        case (.finance, .english):
            [conversation("us-finance", path: "us/business")]
        case (.art, .french):
            [conversation("fr-art", path: "fr/arts")]
        case (.art, .english):
            [conversation("us-art", path: "us/arts"),
             pmc("artnews", name: "ARTnews", feed: "https://www.artnews.com/feed/")]
        case (.sports, .french):
            []
        case (.sports, .english):
            [espn("news", path: "news"), espn("soccer", path: "soccer/news")]
        case (.entertainment, .french):
            [numerama("pop-culture", path: "pop-culture/")]
        case (.tech, .spanish):
            [conversationES("es-tech", path: "ciencia"), eldiario("tecnologia", path: "tecnologia")]
        case (.finance, .spanish):
            [conversationES("es-finance", path: "economia"), eldiario("economia", path: "economia")]
        case (.art, .spanish):
            [conversationES("es-art", path: "arte-humanidades"), eldiario("arte", path: "cultura/arte"),
             eldiario("libros", path: "cultura/libros")]
        case (.sports, .spanish):
            [espnDeportes("news", path: "news"), espnDeportes("soccer", path: "soccer/news")]
        case (.entertainment, .spanish):
            [pmc("billboard-espanol", name: "Billboard Español", feed: "https://www.billboard.com/espanol/feed/"),
             eldiario("cine", path: "cultura/cine"), eldiario("musica", path: "cultura/musica")]
        case (.entertainment, .english):
            [pmc("variety", name: "Variety", feed: "https://variety.com/feed/"),
             pmc("deadline", name: "Deadline", feed: "https://deadline.com/feed/"),
             pmc("thr", name: "The Hollywood Reporter", feed: "https://www.hollywoodreporter.com/feed/")]
        }
    }

    /// Tous les flux, pour les tests et le rapport légal.
    static var allSources: [FeedSource] {
        DiscoverTopic.allCases.flatMap { topic in
            DiscoverLanguage.allCases.flatMap { sources(for: topic, language: $0) }
        }
    }

    /// Langue dont les flux prennent le relais quand `language` n'en a aucun pour un sujet :
    /// l'anglais, la langue de repli du système. L'anglais lui-même n'a pas de repli.
    static func fallbackLanguage(for language: DiscoverLanguage) -> DiscoverLanguage {
        .english
    }

    /// Sources utilisées pour `topic` sur un appareil dans `language`. Quand la langue n'a
    /// aucun flux pour ce sujet, l'anglais prend le relais : un sujet affiché vaut mieux
    /// qu'une puce vide, et la vue signale la langue (`isFallback`).
    ///
    /// - Parameter provider: où lire les flux d'une langue (le catalogue, sauf dans les tests
    ///   qui simulent un sujet sans flux).
    static func resolvedSources(
        for topic: DiscoverTopic,
        language: DiscoverLanguage,
        provider: (DiscoverTopic, DiscoverLanguage) -> [FeedSource] = { sources(for: $0, language: $1) }
    ) -> (sources: [FeedSource], isFallback: Bool) {
        let own = provider(topic, language)
        let fallback = fallbackLanguage(for: language)
        if !own.isEmpty || fallback == language { return (own, false) }
        return (provider(topic, fallback), true)
    }
}
