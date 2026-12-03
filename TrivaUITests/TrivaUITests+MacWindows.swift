//
//  TrivaUITests+MacWindows.swift
//  TrivaUITests
//
//  Bug signalé par Ben (02/12) : sur Mac, après deux ⌘N, la 3e fenêtre apparaît puis disparaît
//  au bout d'environ 1 s. Scénarios : fenêtres vides ; fenêtres avec une question ; après relancement.
//

import XCTest

#if os(macOS)
extension TrivaUITests {
    /// Fenêtres vides : 3 fenêtres doivent rester ouvertes.
    @MainActor
    func testMac_troisFenetres_restentOuvertes() throws {
        launchApp()
        let app = try XCTUnwrap(app)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        let initial = app.windows.count
        for expected in (initial + 1)...(initial + 2) {
            pressNewWindow(app, expecting: expected)
        }
    }

    /// Une question (calcul, sans réseau) dans chaque fenêtre avant le ⌘N suivant.
    @MainActor
    func testMac_troisFenetres_avecQuestions() throws {
        launchApp()
        let app = try XCTUnwrap(app)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        let initial = app.windows.count
        askInFrontWindow(app, "12*3")
        pressNewWindow(app, expecting: initial + 1)
        askInFrontWindow(app, "7*8")
        pressNewWindow(app, expecting: initial + 2)
        logWindows(app, "fin avec questions")
    }

    /// Après relancement (fenêtres restaurées), un ⌘N de plus doit garder toutes les fenêtres.
    @MainActor
    func testMac_apresRelancement_nouvelleFenetre() throws {
        // XCUITest peut lancer l'app sans restauration d'état : on la force, comme chez Ben.
        launchApp(extraArguments: ["-ApplePersistenceIgnoreState", "NO", "-NSQuitAlwaysKeepsWindows", "YES"])
        let app = try XCTUnwrap(app)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        askInFrontWindow(app, "5*5")
        pressNewWindow(app, expecting: app.windows.count + 1)
        askInFrontWindow(app, "9*9")
        let before = app.windows.count
        logWindows(app, "avant relancement")
        // Comme Ben : ⌘Q (une fermeture forcée n'enregistre pas l'état des fenêtres).
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "Triva ne s'est pas fermée après ⌘Q")
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        settle(4)
        logWindows(app, "après relancement")
        XCTAssertEqual(app.windows.count, before, "fenêtres restaurées")
        pressNewWindow(app, expecting: app.windows.count + 1)
    }

    /// Cas de Ben : réglage macOS par défaut (fenêtres fermées en quittant), relancement, puis deux ⌘N.
    @MainActor
    func testMac_reglageParDefaut_relancement_deuxNouvellesFenetres() throws {
        launchApp(extraArguments: ["-ApplePersistenceIgnoreState", "NO"])
        let app = try XCTUnwrap(app)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        askInFrontWindow(app, "4*4")
        pressNewWindow(app, expecting: app.windows.count + 1)
        askInFrontWindow(app, "6*6")
        pressNewWindow(app, expecting: app.windows.count + 1)
        askInFrontWindow(app, "3*3")
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        settle(4)
        logWindows(app, "après relancement (réglage par défaut)")
        let start = app.windows.count
        pressNewWindow(app, expecting: start + 1)
        pressNewWindow(app, expecting: start + 2)
    }

    // MARK: - Aides

    @MainActor
    private func pressNewWindow(_ app: XCUIApplication, expecting expected: Int) {
        app.typeKey("n", modifierFlags: .command)
        let deadline = Date.now.addingTimeInterval(8)
        while app.windows.count < expected, Date.now < deadline { settle(0.2) }
        logWindows(app, "juste après ⌘N (attendu \(expected))")
        // Le bug : la fenêtre disparaît environ 1 s après être apparue.
        settle(3)
        logWindows(app, "3 s après ⌘N")
        XCTAssertEqual(app.windows.count, expected, "fenêtres 3 s après ⌘N : \(titles(app))")
    }

    @MainActor
    private func askInFrontWindow(_ app: XCUIApplication, _ question: String) {
        let front = app.windows.element(boundBy: 0)
        let input = front.descendants(matching: .any)["chat.input"]
        guard input.waitForExistence(timeout: 10) else {
            return XCTFail("Barre de saisie absente dans la fenêtre de devant : \(titles(app))")
        }
        input.click()
        input.typeText(question + "\n")
        settle(4)
    }

    @MainActor
    private func logWindows(_ app: XCUIApplication, _ moment: String) {
        let text = "[\(moment)] \(app.windows.count) fenêtres : \(titles(app))"
        XCTContext.runActivity(named: text) { _ in }
        print("FENETRES " + text)
    }

    @MainActor
    private func titles(_ app: XCUIApplication) -> [String] {
        app.windows.allElementsBoundByIndex.map { $0.title }
    }

    private func settle(_ seconds: TimeInterval) {
        RunLoop.current.run(until: .now.addingTimeInterval(seconds))
    }
}
#endif
