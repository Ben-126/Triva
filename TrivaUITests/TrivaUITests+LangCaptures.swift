//
//  TrivaUITests+LangCaptures.swift
//  TrivaUITests
//
//  Mission V1 du chantier 2.6 (traduction) : captures de l'interface dans une autre langue.
//

import XCTest

/// Captures d'écran des écrans de Triva dans une langue choisie par l'environnement. Ce ne sont PAS des
/// tests de non-régression : aucune assertion ne bloque, chaque écran manquant est noté dans `journal.txt`
/// et le parcours continue. Sans `TRIVA_CAPTURE_DIR`, tous ces tests sont ignorés.
///
/// Lancement (`xcodebuild test-without-building … -only-testing:TrivaUITests/TrivaUITests/<test>`) :
/// `TEST_RUNNER_TRIVA_CAPTURE_DIR=<dossier>` (obligatoire), `TEST_RUNNER_TRIVA_LANG=en|es|fr`,
/// `TEST_RUNNER_TRIVA_PSEUDO=YES` (pseudo-langue « Double-Length » : `-NSDoubleLocalizedStrings YES`),
/// `TEST_RUNNER_TRIVA_QUESTION=<texte>` (remplace la question de `testLang_b`),
/// `TEST_RUNNER_TRIVA_NOANSWER=YES` (pas de génération : écrans seulement).
///
/// Tout passe par des identifiants d'accessibilité, jamais par un libellé : la langue change les libellés.
/// Le lancement est propre à ce fichier (`launchApp` impose le français dans ses arguments).
extension TrivaUITests {
    // MARK: - Environnement

    private var lcEnvironment: [String: String] { ProcessInfo.processInfo.environment }

    private var lcDirectory: URL? {
        lcEnvironment["TRIVA_CAPTURE_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private var lcLanguage: String { lcEnvironment["TRIVA_LANG"] ?? "en" }
    private var lcIsPseudo: Bool { lcEnvironment["TRIVA_PSEUDO"] == "YES" }

    private var lcLocale: String {
        switch lcLanguage {
        case "es": "es_ES"
        case "fr": "fr_FR"
        default: "en_US"
        }
    }

    /// Une question de recherche qui demande une recherche web, dans la langue de l'interface.
    private var lcQuestion: String {
        if let custom = lcEnvironment["TRIVA_QUESTION"], !custom.isEmpty { return custom }
        switch lcLanguage {
        case "es": return "Busca el precio de una entrada para la Torre Eiffel"
        case "fr": return "Cherche le prix d'un billet pour la tour Eiffel"
        default: return "Search for the price of a ticket to the Eiffel Tower"
        }
    }

    // MARK: - Journal et captures

    private func lcLog(_ text: String) {
        guard let directory = lcDirectory else { return }
        let stamp = Date.now.formatted(date: .omitted, time: .standard)
        let line = "\(stamp) \(text)\n"
        let file = directory.appendingPathComponent("journal.txt")
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: file)
        }
    }

    private func lcPNG() -> Data {
        #if os(macOS)
        // Mac : la fenêtre de Triva seulement, jamais l'écran entier (le reste du bureau est à Ben).
        return app.windows.firstMatch.screenshot().pngRepresentation
        #else
        return XCUIScreen.main.screenshot().pngRepresentation
        #endif
    }

    /// L'écran en PNG, nommé `<nom>.png`. Rend les octets (pour détecter la fin d'un défilement).
    @discardableResult
    private func lcShot(_ name: String) -> Data? {
        guard let directory = lcDirectory else { return nil }
        let png = lcPNG()
        do {
            try png.write(to: directory.appendingPathComponent("\(name).png"))
            lcLog("capture \(name)")
        } catch {
            lcLog("ÉCHEC écriture \(name) : \(error.localizedDescription)")
        }
        return png
    }

    private func lcPrepare() throws {
        guard lcDirectory != nil else { throw XCTSkip("TEST_RUNNER_TRIVA_CAPTURE_DIR absent : captures de langue seulement (mission V1, 2.6).") }
        continueAfterFailure = true
    }

    // MARK: - Lancement

    /// `engine` : valeur épinglée (`none` = premier lancement). `showsAINotice` : laisse l'écran d'information IA.
    /// `extra` : arguments en plus (instances neutres, sélection cloud…).
    private func lcLaunch(engine: String? = "appleIntelligence", showsAINotice: Bool = false, extra: [String] = []) {
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        let application = XCUIApplication()
        var arguments = ["-AppleLanguages", "(\(lcLanguage))", "-AppleLocale", lcLocale]
        if lcIsPseudo { arguments += ["-NSDoubleLocalizedStrings", "YES"] }
        if !showsAINotice { arguments += ["-\(StoredKey.aiNoticeAcknowledged)", "YES"] }
        if let engine { arguments += ["-\(StoredKey.engine)", engine] }
        arguments += ["-\(StoredKey.responseMode)", "quick"]
        application.launchArguments = arguments + extra
        application.launch()
        app = application
        addUIInterruptionMonitor(withDescription: "Alerte système") { alert in
            for title in ["Allow", "Autoriser", "Permitir", "OK"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
        if !application.wait(for: .runningForeground, timeout: Timeout.launch) { lcLog("ÉCHEC : l'app n'est pas au premier plan") }
        arrangeWindowOnPad()
        lcLog("lancement : langue \(lcLanguage), pseudo \(lcIsPseudo), arguments \(arguments.joined(separator: " "))")
    }

    /// Arguments qui remplacent la liste d'instances embarquée par une liste neutre (jamais l'instance de Ben).
    private var lcNeutralInstances: [String] { ["-\(StoredKey.neutralInstances)", "YES"] }

    // MARK: - Gestes

    @discardableResult
    private func lcTap(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 8) -> Bool {
        guard element.waitForExistence(timeout: timeout) else {
            lcLog("ÉCHEC : \(label) introuvable")
            return false
        }
        element.tap()
        return true
    }

    private func lcScrollDown() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.1, thenDragTo: end)
    }

    /// Capture, défile d'une page, recommence : s'arrête quand deux captures se suivent à l'identique.
    private func lcShotScrolling(_ name: String, maxPages: Int = 8) {
        var previous: Data?
        for page in 1...maxPages {
            let png = lcShot("\(name)-p\(page)")
            if let previous, let png, previous == png {
                try? FileManager.default.removeItem(at: lcDirectory!.appendingPathComponent("\(name)-p\(page).png"))
                lcLog("fin du défilement de \(name) à la page \(page - 1)")
                return
            }
            previous = png
            lcScrollDown()
        }
    }

    /// Défile jusqu'à ce que l'élément soit touchable (par coordonnées : sur iPad la première liste est la barre latérale).
    private func lcScrollTo(_ element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable), swipes < 10 {
            lcScrollDown()
            swipes += 1
        }
    }

    private func lcScrollToTop() {
        for _ in 0..<8 { app.swipeDown() }
    }

    /// Un espace par son identifiant (barre d'onglets) ; sur iPad à barre latérale, par l'ordre des lignes.
    private func lcOpen(_ space: Space) {
        if app.keyboards.firstMatch.exists, element("chat.dismissKeyboard").exists { element("chat.dismissKeyboard").tap() }
        let tab = element(space.tabIdentifier)
        if tab.waitForExistence(timeout: 5) {
            tab.tap()
            return
        }
        let index = Space.allCases.firstIndex(of: space) ?? 0
        let cell = app.collectionViews.firstMatch.cells.element(boundBy: index)
        if !cell.waitForExistence(timeout: 3) {
            let toggle = app.buttons["ToggleSidebar"]
            if toggle.waitForExistence(timeout: 3) { toggle.tap() }
        }
        lcTap(cell, "ligne \(space.rawValue) de la barre latérale")
    }

    /// Retour de la pile de navigation : identifiant système, sinon le premier bouton de la barre de navigation.
    private func lcBack() {
        let byIdentifier = app.buttons.matching(identifier: "BackButton").firstMatch
        if byIdentifier.waitForExistence(timeout: 3) {
            byIdentifier.tap()
            return
        }
        let first = app.navigationBars.firstMatch.buttons.firstMatch
        if first.exists { first.tap() } else { lcLog("ÉCHEC : retour introuvable") }
    }

    /// Ferme la feuille du dessus : son identifiant propre, sinon le premier bouton (à gauche) de sa barre.
    private func lcCloseSheet(_ identifier: String) {
        let byIdentifier = element(identifier)
        if byIdentifier.waitForExistence(timeout: 2) {
            byIdentifier.tap()
            return
        }
        let first = app.navigationBars.firstMatch.buttons.firstMatch
        if first.exists { first.tap() } else { lcLog("ÉCHEC : fermeture de \(identifier) impossible") }
    }

    /// Pousse une ligne des Réglages, capture (avec défilement si `scrolling`), revient.
    private func lcPush(_ identifier: String, _ shot: String, scrolling: Bool = false) {
        let row = element(identifier)
        lcScrollTo(row)
        guard lcTap(row, identifier) else { return }
        // Laisse l'écran se poser (réseau, listes) sans pause fixe : attend un retour possible.
        _ = app.buttons.matching(identifier: "BackButton").firstMatch.waitForExistence(timeout: 5)
        if scrolling { lcShotScrolling(shot, maxPages: 4) } else { lcShot(shot) }
        lcBack()
        _ = element(identifier).waitForExistence(timeout: 5)
    }

    // MARK: - Parcours

    /// Premier lancement : information sur l'IA, choix du moteur, clé de recherche, Recherche vide.
    @objc func testLang_a_premierLancement() throws {
        try lcPrepare()
        lcLaunch(engine: "none", showsAINotice: true)
        if element("onboarding.aiNotice.continue").waitForExistence(timeout: Timeout.launch) {
            lcShot("01-information-ia")
            lcTap(element("onboarding.aiNotice.continue"), "continuer (information IA)")
        } else {
            lcLog("information IA absente")
        }
        guard element("engine.continue").waitForExistence(timeout: Timeout.launch) else {
            lcLog("ÉCHEC : écran de choix du moteur absent")
            return
        }
        lcShot("02-choix-moteur")
        if lcTap(element("engine.card.mlxLocal"), "carte MLX") { lcShot("03-choix-moteur-mlx") }
        if lcTap(element("engine.card.cloudBYOK"), "carte clé API") { lcShot("04-choix-moteur-cle-api") }
        lcTap(element("engine.card.appleIntelligence"), "carte Apple Intelligence")
        lcTap(element("engine.continue"), "continuer (moteur)")
        if element("onboarding.searchKey.start").waitForExistence(timeout: 15) {
            lcShot("05-cle-de-recherche-invitation")
            if lcTap(element("onboarding.searchKey.add"), "ajouter une clé de recherche", timeout: 3) {
                lcShot("06-cle-de-recherche-ajout")
                lcTap(element("onboarding.searchKey.close"), "fermer l'ajout de clé")
            }
            lcTap(element("onboarding.searchKey.start"), "commencer")
        }
        guard element("search.engineBadge").waitForExistence(timeout: Timeout.launch) else {
            lcLog("ÉCHEC : Recherche absente après le choix du moteur")
            return
        }
        lcShot("07-recherche-vide")
        if lcTap(element("chat.input"), "barre de saisie") {
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 20)
            lcShot("08-recherche-vide-clavier")
        }
    }

    /// Recherche réelle (question dans `lcQuestion`), réponse, sources, favori, Bibliothèque, Favoris.
    @objc func testLang_b_recherche_reponse() throws {
        try lcPrepare()
        lcLaunch()
        let input = element("chat.input")
        guard firstExisting([input, element("search.setupRequirement")], timeout: Timeout.launch) == input else {
            lcLog("ÉCHEC : barre de saisie absente (moteur non prêt)")
            lcShot("00-moteur-non-pret")
            return
        }
        lcShot("10-recherche-vide")
        if lcTap(element("chat.responseMode"), "mode de réponse", timeout: 4) {
            lcShot("11-mode-de-reponse-menu")
            if !lcTap(element("chat.responseMode.quick"), "mode rapide", timeout: 3) {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
            }
        }
        if lcLanguage != "fr", lcEnvironment["TRIVA_NOANSWER"] == "YES" { return }
        lcTap(input, "barre de saisie")
        if !app.keyboards.firstMatch.waitForExistence(timeout: Timeout.stop / 3) { input.tap() }
        input.typeText(lcQuestion)
        lcShot("12-question-saisie")
        let send = element("chat.send")
        if !waitUntil(send, "enabled == true", timeout: 10) { lcLog("ÉCHEC : envoi inactif") }
        send.tap()
        _ = element("chat.question").waitForExistence(timeout: 15)
        lcShot("13-generation-en-cours")
        guard let end = firstExisting([element("chat.favorite"), element("chat.error")], timeout: 240) else {
            lcLog("ÉCHEC : pas de fin de réponse après 240 s")
            lcShot("14-sans-fin")
            return
        }
        lcLog("fin de réponse : \(end.identifier), sources=\(elements("source.link").count)")
        if app.keyboards.firstMatch.exists { lcShot("14-reponse-clavier-ouvert") }
        if element("chat.dismissKeyboard").exists { element("chat.dismissKeyboard").tap() }
        // Un glissement dans le fil ferme le clavier (comme le ferait l'utilisateur), puis on remonte en haut.
        if app.keyboards.firstMatch.exists {
            threadPoint.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)))
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        }
        for _ in 0..<4 { threadPoint.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))) }
        lcShot("15-reponse-haut")
        lcShotScrolling("16-reponse-defilement", maxPages: 6)
        if end.identifier == "chat.favorite", lcTap(end, "étoile favori", timeout: 3) { lcShot("17-reponse-favori") }
        lcOpen(.library)
        _ = element("library.row").waitForExistence(timeout: 8)
        lcShot("18-bibliotheque")
        lcOpen(.favorites)
        _ = element("favorites.row").waitForExistence(timeout: 8)
        lcShot("19-favoris")
        let row = elements("favorites.row").firstMatch
        if row.exists {
            row.tap()
            _ = element("citation.text").waitForExistence(timeout: 10)
            lcShot("20-favoris-detail")
        }
    }

    /// Réglages : liste complète, puis chaque écran poussé et chaque feuille, puis les pages de « À propos ».
    @objc func testLang_c_reglages() throws {
        try lcPrepare()
        lcLaunch(extra: lcNeutralInstances)
        guard element("search.engineBadge").waitForExistence(timeout: Timeout.launch) else {
            lcLog("ÉCHEC : Recherche absente")
            return
        }
        lcOpen(.settings)
        _ = element("settings.changeEngine").waitForExistence(timeout: 10)
        lcShotScrolling("30-reglages")
        lcScrollToTop()
        if lcTap(element("settings.changeEngine"), "Changer de moteur") {
            _ = element("engine.card.mlxLocal").waitForExistence(timeout: 10)
            lcShot("31-feuille-moteur")
            lcCloseSheet("engine.cancel")
            _ = element("engine.card.mlxLocal").waitForNonExistence(timeout: 10)
        }
        if lcTap(element("settings.apiKeys"), "Clés API") {
            _ = element("apiKeys.close").waitForExistence(timeout: 10)
            lcShotScrolling("32-cles-api", maxPages: 3)
            if lcTap(element("apiKeys.addCustomProvider"), "Ajouter un fournisseur", timeout: 3) {
                lcShot("33-fournisseur-personnalise")
                lcBack()
            }
            lcCloseSheet("apiKeys.close")
            _ = element("apiKeys.close").waitForNonExistence(timeout: 10)
        }
        lcPush("settings.cloudModel", "34-fournisseur-et-modele", scrolling: true)
        lcPush("settings.searchKeys", "35-cles-de-recherche", scrolling: true)
        lcPush("settings.advanced", "36-avance")
        lcAdvancedInstances()
        lcPush("settings.mlxStorage", "38-modeles-mlx")
        lcPush("settings.about.licenses", "39-licences")
        lcOpenWebRow("settings.about.privacy", "40-page-confidentialite")
        lcOpenWebRow("settings.about.support", "41-page-assistance")
    }

    private func lcAdvancedInstances() {
        guard lcTap(element("settings.advanced"), "Avancé") else { return }
        _ = app.buttons.matching(identifier: "BackButton").firstMatch.waitForExistence(timeout: 5)
        let instances = element("settings.searxngInstances")
        if lcTap(instances, "Instances SearXNG") {
            _ = app.buttons.matching(identifier: "BackButton").firstMatch.waitForExistence(timeout: 5)
            lcShotScrolling("37-instances-searxng", maxPages: 3)
            lcBack()
        }
        lcBack()
    }

    /// Une page web des mentions légales, dans le navigateur intégré. Le réseau peut manquer : journal.
    private func lcOpenWebRow(_ identifier: String, _ shot: String) {
        let row = element(identifier)
        lcScrollTo(row)
        guard lcTap(row, identifier) else { return }
        _ = element("browser.window").waitForExistence(timeout: 10)
        _ = element("browser.back").waitForExistence(timeout: 10)
        // Laisse la page se charger : attente sur une condition qui n'arrive pas, bornée.
        _ = element("browser.never").waitForExistence(timeout: 8)
        lcShot(shot)
        let url = element("browser.window")
        lcLog("\(shot) : navigateur présent=\(url.exists)")
        if element("browser.openExternally").exists { lcLog("\(shot) : lien externe disponible") }
        // Retour aux Réglages : le navigateur est une feuille ou une fenêtre ; on tente de la fermer.
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        else if app.buttons["OK"].exists { app.buttons["OK"].tap() }
        else if app.buttons["Listo"].exists { app.buttons["Listo"].tap() }
        else if app.buttons["Terminé"].exists { app.buttons["Terminé"].tap() }
        else { app.swipeDown(velocity: .fast) }
    }

    /// Découvrir : le fil (ou son état d'erreur), un sujet, plusieurs pages.
    @objc func testLang_d_decouvrir() throws {
        try lcPrepare()
        lcLaunch()
        guard element("search.engineBadge").waitForExistence(timeout: Timeout.launch) else {
            lcLog("ÉCHEC : Recherche absente")
            return
        }
        lcOpen(.discover)
        let outcome = firstExisting(
            [element("discover.article"), element("discover.failure"), element("discover.empty")],
            timeout: Timeout.discover
        )
        lcLog("Découvrir : \(outcome?.identifier ?? "aucune issue")")
        lcShotScrolling("50-decouvrir", maxPages: 4)
        lcScrollToTop()
        let chips = elements("discover.chip")
        if chips.count > 1 {
            chips.element(boundBy: 1).tap()
            _ = element("discover.article").waitForExistence(timeout: 30)
            lcShot("51-decouvrir-sujet")
        }
    }

    /// Feuille de consentement avant le premier envoi à une IA cloud : sélection simulée (fournisseur OpenAI),
    /// aucune clé, rien n'est envoyé (« Annuler »). Sélection écrite en données de liste de propriétés.
    @objc func testLang_e_consentement() throws {
        try lcPrepare()
        let json = #"{"providerID":"openai","model":"gpt-4o"}"#
        let hex = json.utf8.map { String(format: "%02x", $0) }.joined()
        lcLaunch(engine: "cloudBYOK", extra: ["-byok.activeSelection", "<\(hex)>"])
        let input = element("chat.input")
        guard firstExisting([input, element("search.setupRequirement")], timeout: Timeout.launch) == input else {
            lcLog("ÉCHEC : barre de saisie absente avec la sélection cloud")
            lcShot("60-cloud-non-pret")
            return
        }
        lcShot("60-recherche-cle-api")
        lcTap(input, "barre de saisie")
        if !app.keyboards.firstMatch.waitForExistence(timeout: Timeout.stop / 3) { input.tap() }
        input.typeText("test")
        let send = element("chat.send")
        _ = waitUntil(send, "enabled == true", timeout: 10)
        send.tap()
        guard element("consent.title").waitForExistence(timeout: 15) else {
            lcLog("ÉCHEC : feuille de consentement absente")
            lcShot("61-sans-consentement")
            return
        }
        lcShot("61-consentement")
        lcScrollDown()
        lcShot("62-consentement-bas")
        lcCloseSheet("consent.cancel")
        _ = element("chat.error").waitForExistence(timeout: 5)
        lcShot("63-apres-annulation")
    }

    #if os(macOS)
    /// Mac, lecture seule : Découvrir puis la fenêtre des Réglages, chaque fenêtre de Triva en PNG (jamais l'écran
    /// entier). Ni Recherche, ni Bibliothèque, ni Favoris : ils montrent les vraies données de Ben. Aucune
    /// question posée, aucun réglage touché. À lancer seulement par `xcodebuild test`.
    @objc func testLang_m_mac_decouvrir_reglages() throws {
        try lcPrepare()
        lcLaunch()
        guard app.windows.firstMatch.waitForExistence(timeout: Timeout.launch) else {
            lcLog("ÉCHEC : aucune fenêtre")
            return
        }
        app.typeKey("2", modifierFlags: .command)
        let outcome = firstExisting(
            [element("discover.article"), element("discover.failure"), element("discover.empty")],
            timeout: 60
        )
        lcLog("Découvrir : \(outcome?.identifier ?? "aucune issue")")
        lcShot("70-mac-decouvrir")
        app.typeKey(",", modifierFlags: .command)
        _ = element("settings.changeEngine").waitForExistence(timeout: 15)
        lcShot("71-mac-reglages")
        let scrollTarget = element("settings.changeEngine")
        for page in 2...5 {
            if scrollTarget.exists { scrollTarget.scroll(byDeltaX: 0, deltaY: -700) } else { app.windows.firstMatch.scroll(byDeltaX: 0, deltaY: -700) }
            lcShot("71-mac-reglages-p\(page)")
        }
        lcLog("fenêtres : \(app.windows.count)")
    }
    #endif
}
