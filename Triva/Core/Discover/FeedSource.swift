//
//  FeedSource.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import Foundation

/// Un flux RSS/Atom public qui alimente Découvrir.
///
/// ## Règle d'entrée dans le catalogue
/// Un flux n'entre ici que si les conditions d'usage de son éditeur AUTORISENT clairement
/// la reprise du flux (titre, extrait, lien) dans une application : autorisation écrite
/// explicite (« les flux RSS peuvent être reproduits librement », Numerama et Frandroid),
/// licence ouverte (The Conversation, CC BY-ND) ou règles de reprise acceptables
/// (ESPN, PMC). Un silence, un « usage personnel » ou une interdiction de rediffusion suffisent à
/// exclure un flux. Une licence Creative Commons « pas d'usage commercial » (elDiario.es, CC BY-NC)
/// n'est PAS un « usage personnel » : elle autorise la reprise publique tant que l'app est gratuite et
/// sans publicité (`isNonCommercialLicence`). `termsURL` pointe vers la page qui a été lue ;
/// `Triva/Core/Discover/DiscoverFeedCatalog.swift` résume ce qu'elle dit.
///
/// ## Ce que chaque source impose à l'affichage
/// - ESPN et PMC : lien vers l'article chez l'éditeur, mention de la source, aucun
///   changement de titre, de résumé ni d'adresse (`FeedText` ne fait que retirer le balisage).
///   PMC (Penske Media) : aucune image, § 14 de ses conditions (`usesThumbnails == false`).
/// - The Conversation (CC BY-ND) : pas de modification de l'article, et seul le `summary` du
///   flux sert d'extrait (jamais le corps). Ses images sont soumises à des droits tiers
///   (agences) : `usesThumbnails == false`.
nonisolated struct FeedSource: Sendable, Equatable, Identifiable {
    /// Identifiant stable, en minuscules (« numerama-tech »).
    let id: String
    /// Nom d'éditeur affiché dans la ligne de l'article (« Numerama »).
    let name: String
    let url: URL
    /// Page des conditions d'usage lue au moment de l'ajout au catalogue.
    let termsURL: URL
    /// Faux si l'éditeur ne garantit pas les droits de ses images : pas de vignette.
    let usesThumbnails: Bool
    /// Faux si les conditions de l'éditeur interdisent qu'une IA utilise ses articles pour
    /// produire du contenu (Numerama). Aucune action de l'app ne doit alors envoyer cet
    /// article, ni son titre, à un moteur d'IA : l'article reste lisible et ouvrable dans
    /// le navigateur. Les conditions sont lues dans `termsURL`.
    let allowsAIUse: Bool
    /// Langue dans laquelle la source annonce écrire. Seulement quand un flux mêle d'autres
    /// langues à la sienne (The Conversation España republie parfois un article resté en
    /// anglais) : `FeedLanguageGuard` écarte alors les articles d'une autre langue. `nil` : aucun
    /// filtre, c'est le cas de tous les autres flux.
    let expectedLanguage: DiscoverLanguage?
    /// Vrai si, à défaut d'image déclarée (`media:*`, `enclosure`), la première image du corps
    /// HTML du flux (`<img>` dans `content:encoded`) sert de vignette. Un indicateur PAR SOURCE,
    /// jamais un repli global : seul un éditeur qui autorise la reprise de son flux « tel quel »
    /// (Numerama, Frandroid) l'obtient. Sans effet si `usesThumbnails` est faux.
    let usesBodyImage: Bool
    /// Vrai si la licence de l'éditeur est « pas d'usage commercial » (CC BY-NC, elDiario.es).
    /// Triva étant gratuite, sans publicité ni abonnement, l'usage est compatible ; si l'app
    /// devenait payante, ces sources seraient à retirer (un test les liste).
    let isNonCommercialLicence: Bool
    /// Nombre maximal de caractères de l'extrait gardé, `nil` sans limite. Pour un éditeur dont
    /// le flux met l'article ENTIER dans `description` (elDiario.es : 1 600 à 21 000 caractères) :
    /// Triva cite un extrait, jamais l'article.
    let summaryLimit: Int?

    init(
        id: String, name: String, url: URL, termsURL: URL,
        usesThumbnails: Bool = true, allowsAIUse: Bool = true,
        expectedLanguage: DiscoverLanguage? = nil,
        usesBodyImage: Bool = false,
        isNonCommercialLicence: Bool = false,
        summaryLimit: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.termsURL = termsURL
        self.usesThumbnails = usesThumbnails
        self.allowsAIUse = allowsAIUse
        self.expectedLanguage = expectedLanguage
        self.usesBodyImage = usesBodyImage
        self.isNonCommercialLicence = isNonCommercialLicence
        self.summaryLimit = summaryLimit
    }
}
