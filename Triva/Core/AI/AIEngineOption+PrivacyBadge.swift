//
//  AIEngineOption+PrivacyBadge.swift
//  Triva
//

import Foundation

extension AIEngineOption {
    /// Icône, libellé et légende de confidentialité associés à ce moteur (voir DESIGN.md,
    /// section "Badge moteur IA"). Source unique de vérité : la mention "sur l'appareil" ne
    /// doit apparaître que pour les moteurs réellement locaux, jamais pour `.cloudBYOK`.
    ///
    /// Pour Apple Intelligence, c'est le badge du modèle SUR L'APPAREIL : celui de toute l'app tant
    /// que le cloud privé d'Apple n'est pas proposé. Un écran qui connaît le modèle réellement
    /// retenu passe par `privacyBadge(appleRoute:)`.
    var privacyBadge: (icon: String, text: String, caption: String) {
        switch self {
        case .appleIntelligence:
            (
                "lock.fill",
                String(localized: "Apple Intelligence · Sur l'appareil", comment: "Titre du badge de confidentialité du moteur d'IA Apple Intelligence : le traitement se fait sur l'appareil, rien ne part sur Internet. « moteur » = moteur d'IA."),
                String(localized: "Aucune IA cloud utilisée", comment: "Légende du badge de confidentialité d'un moteur d'IA local : aucun service d'IA en ligne n'est utilisé.")
            )
        case .mlxLocal:
            (
                "lock.fill",
                String(localized: "Modèle local (MLX) · Sur l'appareil", comment: "Titre du badge de confidentialité du moteur d'IA local (modèle MLX téléchargé) : le traitement se fait sur l'appareil. MLX est un nom de technologie, à ne pas traduire."),
                String(localized: "Aucune IA cloud utilisée", comment: "Légende du badge de confidentialité d'un moteur d'IA local : aucun service d'IA en ligne n'est utilisé.")
            )
        case .cloudBYOK:
            (
                "key.fill",
                String(localized: "Clé API personnelle", comment: "Nom d'un moteur d'IA en ligne : celui qui utilise la clé API personnelle de l'utilisateur chez un fournisseur. Sert de nom de carte dans le choix du moteur, de titre de section des Réglages et de titre du badge de confidentialité du moteur. « Clé » = clé API."),
                String(localized: "Envoyé directement à ton fournisseur — jamais à un serveur Triva", comment: "Légende du badge de confidentialité du moteur d'IA en ligne : les données partent de l'appareil vers le fournisseur choisi par l'utilisateur ; Triva n'a aucun serveur.")
            )
        }
    }

    /// Badge du modèle que le prochain envoi utilisera (mission A4). `appleRoute` : la route de
    /// `AppleIntelligenceModelCoordinator.displayedRoute(isOffline:)`, ignorée pour les autres
    /// moteurs ; `nil` = le badge historique.
    ///
    /// - Cloud privé : jamais « Sur l'appareil », jamais « Aucune IA cloud » (ce serait faux : la
    ///   demande part chez Apple). La légende dit où elle part et ce qu'Apple garantit (prompts
    ///   jamais conservés, WWDC26 session 319).
    /// - Sur l'appareil après un quota atteint : la seule mention de repli visible (voulue par
    ///   Ben) ; les autres replis gardent la légende historique, vraie elle aussi.
    /// - Sur l'appareil sinon (choix de l'utilisateur, cloud non proposé) : exactement le badge
    ///   d'avant A4 (`privacyBadge`), mot pour mot — `TrivaUITests` le vérifie.
    func privacyBadge(appleRoute: AppleModelRoute?) -> (icon: String, text: String, caption: String) {
        guard self == .appleIntelligence, let appleRoute else { return privacyBadge }
        switch (appleRoute.kind, appleRoute.fallback) {
        case (.privateCloud, _):
            return (
                "lock.icloud.fill",
                String(localized: "Apple · Cloud privé", comment: "Titre du badge de confidentialité : Apple Intelligence utilise le « Private Cloud Compute » d'Apple (cloud privé d'Apple)."),
                String(localized: "Envoyé au cloud privé d'Apple, rien n'y est conservé", comment: "Légende du badge de confidentialité du cloud privé d'Apple : la demande part chez Apple, qui ne conserve rien.")
            )
        case (.onDevice, .quotaReached):
            return (
                privacyBadge.icon,
                privacyBadge.text,
                String(localized: "Limite du cloud privé atteinte : réponses sur l'appareil", comment: "Légende du badge de confidentialité : le quota du cloud privé d'Apple est atteint, les réponses sont donc calculées sur l'appareil.")
            )
        case (.onDevice, _):
            return privacyBadge
        }
    }
}
