//
//  TrivaShortcutCatalog.swift
//  Triva
//
//  Chantier 2.2 (M1) : catalogue de TOUS les raccourcis clavier de l'app (barre de menus,
//  Mac et iPad, et ceux restés dans les vues). Logique pure : décrit l'état cible du
//  chantier 2.2 ; les missions M2 à M5 y branchent les menus. Un test vérifie qu'aucun
//  raccourci n'est en double et qu'aucun ne masque un raccourci du système.
//

import Foundation

nonisolated struct ShortcutModifiers: OptionSet, Sendable, Hashable {
    let rawValue: Int
    static let command = ShortcutModifiers(rawValue: 1 << 0)
    static let shift = ShortcutModifiers(rawValue: 1 << 1)
    static let option = ShortcutModifiers(rawValue: 1 << 2)
    static let control = ShortcutModifiers(rawValue: 1 << 3)
}

nonisolated struct ShortcutPlatforms: OptionSet, Sendable, Hashable {
    let rawValue: Int
    static let mac = ShortcutPlatforms(rawValue: 1 << 0)
    static let iPad = ShortcutPlatforms(rawValue: 1 << 1)
    static let iPhone = ShortcutPlatforms(rawValue: 1 << 2)
    static let allSingles: [ShortcutPlatforms] = [.mac, .iPad, .iPhone]
}

/// Où le raccourci est actif. `.global` : toute la fenêtre. Deux raccourcis de contextes
/// différents (hors global) peuvent partager la même touche.
nonisolated enum ShortcutContext: Sendable, Hashable {
    case global, discover, library, composer, imageViewer, sheet
}

/// Où il est déclaré : dans la barre de menus (`.commands`) ou dans une vue.
nonisolated enum ShortcutSource: Sendable, Hashable {
    case menu, view
}

nonisolated struct TrivaShortcut: Sendable, Hashable, Identifiable {
    let id: String
    let title: String
    /// Une seule lettre, un chiffre ou un signe en minuscule (« o », « 1 », « . »),
    /// ou une touche nommée : « escape », « leftArrow », « rightArrow ».
    let key: String
    let modifiers: ShortcutModifiers
    let platforms: ShortcutPlatforms
    let context: ShortcutContext
    let source: ShortcutSource

    /// Forme affichée, ordre d'Apple : ⌃ ⌥ ⇧ ⌘ puis la touche.
    var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + Self.keySymbol(for: key)
    }

    private static func keySymbol(for key: String) -> String {
        switch key {
        case "escape": return "⎋"
        case "leftArrow": return "←"
        case "rightArrow": return "→"
        case "upArrow": return "↑"
        case "downArrow": return "↓"
        case "return": return "↩"
        case "space": return "␣"
        case "tab": return "⇥"
        default: return key.uppercased()
        }
    }
}

nonisolated enum TrivaShortcutCatalog {
    private static func entry(
        _ id: String, _ title: String, _ key: String, _ modifiers: ShortcutModifiers,
        platforms: ShortcutPlatforms = [.mac, .iPad],
        context: ShortcutContext = .global, source: ShortcutSource = .menu
    ) -> TrivaShortcut {
        TrivaShortcut(id: id, title: title, key: key, modifiers: modifiers, platforms: platforms, context: context, source: source)
    }

    /// Titres : textes visibles (menus), validés par Ben le 2027-01-01.
    static let all: [TrivaShortcut] = [
        entry("file.newSearch",
              String(localized: "Nouvelle recherche", comment: "Ouvre une barre de saisie vide pour une nouvelle recherche. Usages : menu Fichier (Mac, iPad), entrée du menu du Dock (Mac), titre d'une fenêtre sans conversation, raccourci Siri et Raccourcis. Une seule traduction pour tous."),
              "n", .command),
        entry("file.newConversation",
              String(localized: "Nouvelle conversation", comment: "Démarre une conversation vide. Trois usages : bouton de la barre d'outils, commande du menu Fichier (Mac, iPad) et titre donné à une conversation dont la question ne contient aucun caractère visible. Une seule traduction pour les trois usages."),
              "o", [.command, .shift]),
        entry("file.attach",
              String(localized: "Joindre des fichiers…", comment: "Menu Fichier (Mac, iPad) : ouvre le choix de fichiers à joindre à la question. Les points de suspension annoncent qu'un écran s'ouvre."),
              "a", [.command, .shift]),
        entry("edit.searchHistory",
              String(localized: "Rechercher dans l'historique", comment: "Cherche parmi les conversations passées. Deux usages : commande du menu Édition (Mac, iPad) et texte indicatif du champ de recherche de la Bibliothèque."),
              "f", .command),
        entry("edit.copyAnswer",
              String(localized: "Copier la réponse", comment: "Copie la réponse de l'IA dans le presse-papiers. Deux usages : libellé VoiceOver et info-bulle du bouton, et commande du menu Édition (Mac, iPad) pour la dernière réponse de Triva."),
              "c", [.command, .shift]),
        entry("go.search",
              String(localized: "Recherche", comment: "Nom commun, pas un verbe. Trois usages : destination où l'on pose des questions à Triva (barre latérale, onglets, menu Aller), paramètre de l'action « Chercher dans l'historique » (le texte à chercher), titre de section des Réglages (où partent les recherches web : clés de recherche, instances)."),
              "1", .command),
        entry("go.discover",
              String(localized: "Découvrir", comment: "Nom de l'espace qui propose des articles d'actualité à découvrir : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet. Nom de fonction, pas une action."),
              "2", .command),
        entry("go.library",
              String(localized: "Bibliothèque", comment: "Nom de l'espace qui liste les conversations passées (l'historique) : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet."),
              "3", .command),
        entry("go.favorites",
              String(localized: "Favoris", comment: "Nom de l'espace qui liste les réponses que l'utilisateur a marquées d'une étoile : destination de la barre latérale, des onglets et du menu Aller, titre de l'écran et nom de l'onglet."),
              "4", .command),
        entry("conversation.stop",
              String(localized: "Arrêter la réponse", comment: "Menu Conversation (Mac, iPad) : interrompt la réponse en cours d'écriture."),
              ".", .command),
        // iPad seulement : sur Mac, la scène Réglages possède déjà ⌘,.
        entry("app.settings",
              String(localized: "Réglages…", comment: "Menu de l'app sur iPad : ouvre les réglages de Triva (pas l'app Réglages du système). Les points de suspension annoncent qu'un écran s'ouvre."),
              ",", .command, platforms: [.iPad]),
        // Restés dans les vues.
        entry("discover.refresh",
              String(localized: "Actualiser Découvrir", comment: "Commande (Mac, iPad, iPhone avec clavier) : recharge la liste d'articles de l'onglet Découvrir."),
              "r", .command, platforms: [.mac, .iPad, .iPhone], context: .discover, source: .view),
        // Chantier 2.7 (Q5) : dicter la question. Mac et iPad (clavier matériel), déclaré dans la barre de saisie.
        entry("composer.dictate",
              String(localized: "Dicter la question", comment: "Démarre ou arrête la dictée vocale de la question dans la barre de saisie. Deux usages : commande de menu (Mac, iPad avec clavier, Maj-Commande-D) et libellé VoiceOver du bouton principal de la barre de saisie quand le champ est vide."),
              "d", [.command, .shift], platforms: [.mac, .iPad], context: .composer, source: .view),
        entry("composer.stopGeneration",
              String(localized: "Arrêter la génération", comment: "Interrompt la réponse en cours d'écriture. Deux usages : commande de menu (Mac, iPad, iPhone avec clavier) et libellé VoiceOver du bouton principal pendant que l'IA rédige."),
              "escape", [], platforms: [.mac, .iPad, .iPhone], context: .composer, source: .view),
        entry("images.previous",
              String(localized: "Image précédente", comment: "Affiche l'image d'avant dans la visionneuse d'images. Deux usages : bouton à icône seule (Mac) et commande de menu avec la touche flèche gauche."),
              "leftArrow", [], platforms: [.mac, .iPad, .iPhone], context: .imageViewer, source: .view),
        entry("images.next",
              String(localized: "Image suivante", comment: "Affiche l'image d'après dans la visionneuse d'images. Deux usages : bouton à icône seule (Mac) et commande de menu avec la touche flèche droite."),
              "rightArrow", [], platforms: [.mac, .iPad, .iPhone], context: .imageViewer, source: .view)
    ]

    static func shortcuts(for platform: ShortcutPlatforms) -> [TrivaShortcut] {
        all.filter { !$0.platforms.isDisjoint(with: platform) }
    }

    // MARK: Doublons

    /// Paires qui se disputent la même touche : même touche, mêmes modificateurs, au moins
    /// une plateforme commune, et des contextes qui se recouvrent (identiques, ou l'un global).
    static func conflicts(in shortcuts: [TrivaShortcut] = all) -> [(TrivaShortcut, TrivaShortcut)] {
        var pairs: [(TrivaShortcut, TrivaShortcut)] = []
        for (index, first) in shortcuts.enumerated() {
            for second in shortcuts[(index + 1)...] where sameKey(first, second)
                && !first.platforms.isDisjoint(with: second.platforms)
                && contextsOverlap(first.context, second.context) {
                pairs.append((first, second))
            }
        }
        return pairs
    }

    private static func sameKey(_ a: TrivaShortcut, _ b: TrivaShortcut) -> Bool {
        a.key.lowercased() == b.key.lowercased() && a.modifiers == b.modifiers
    }

    private static func contextsOverlap(_ a: ShortcutContext, _ b: ShortcutContext) -> Bool {
        a == b || a == .global || b == .global
    }

    // MARK: Raccourcis du système

    private struct Reserved: Hashable {
        let key: String
        let modifiers: ShortcutModifiers
    }

    private static let commonReserved: Set<Reserved> = [
        Reserved(key: "q", modifiers: .command), Reserved(key: "h", modifiers: .command),
        Reserved(key: "m", modifiers: .command), Reserved(key: "w", modifiers: .command),
        Reserved(key: "c", modifiers: .command), Reserved(key: "v", modifiers: .command),
        Reserved(key: "x", modifiers: .command), Reserved(key: "z", modifiers: .command),
        Reserved(key: "z", modifiers: [.command, .shift]), Reserved(key: "a", modifiers: .command),
        Reserved(key: "space", modifiers: .command), Reserved(key: "tab", modifiers: .command)
    ]

    /// ⌘, appartient à la scène Réglages sur Mac ; l'iPad le laisse à l'app.
    private static let macOnlyReserved: Set<Reserved> = [
        Reserved(key: ",", modifiers: .command), Reserved(key: "h", modifiers: [.command, .option]),
        Reserved(key: "`", modifiers: .command), Reserved(key: "f", modifiers: [.command, .control]),
        Reserved(key: "escape", modifiers: [.command, .option])
    ]

    private static func reserved(for platform: ShortcutPlatforms) -> Set<Reserved> {
        platform == .mac ? commonReserved.union(macOnlyReserved) : commonReserved
    }

    /// Raccourcis qui reprennent une combinaison réservée au système sur l'une de leurs plateformes.
    static func systemShadowing(in shortcuts: [TrivaShortcut] = all) -> [TrivaShortcut] {
        shortcuts.filter { shortcut in
            let combination = Reserved(key: shortcut.key.lowercased(), modifiers: shortcut.modifiers)
            return ShortcutPlatforms.allSingles.contains { platform in
                shortcut.platforms.contains(platform) && reserved(for: platform).contains(combination)
            }
        }
    }
}
