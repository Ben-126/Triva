//
//  WidgetUntitledTitleTests.swift
//  TrivaTests
//
//  Chantier 2.6 (mission C10) : le texte « Conversation sans titre » n'est plus écrit dans le fichier de l'App Group
//  par l'app. L'instantané garde un titre VIDE, et c'est le widget (donc le processus qui affiche, dans la langue de
//  l'affichage) qui choisit le texte de remplacement. Les tests tournent en français (`-testLanguage fr`).
//

import Foundation
import Testing
@testable import Triva

@Suite("Titre vide du widget : choisi à l'affichage")
struct WidgetUntitledTitleTests {
    private let id = UUID(uuidString: "7B0C6B2A-2F5D-4C58-9E0B-0F1D4D6A9A11")!
    private let date = Date(timeIntervalSince1970: 1_700_000_000)
    private static let blankTitles = ["", "   ", " \n\t "]

    @Test("Un titre vide ou blanc est enregistré VIDE dans l'instantané, pas remplacé par un texte", arguments: blankTitles)
    func blankTitleIsStoredEmpty(raw: String) {
        let snapshot = WidgetSnapshot(conversationID: id, title: raw, updatedAt: date)
        #expect(snapshot.conversation?.title == "")
    }

    @Test("Le fichier écrit pour le widget ne contient aucun texte d'interface pour une conversation sans titre")
    func writtenFileCarriesNoInterfaceText() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "TrivaWidgetUntitled-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WidgetSnapshotStore(files: AppGroupFileStore(directory: root))

        try store.save(WidgetSnapshot(conversationID: id, title: "  ", updatedAt: date))

        let data = try #require(try AppGroupFileStore(directory: root).read(WidgetSnapshot.fileName))
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("Conversation sans titre"))
        #expect(store.load()?.conversation?.title == "")
    }

    @Test("Le widget montre le texte de remplacement quand le titre enregistré est vide")
    func widgetPicksFallbackForEmptyTitle() {
        let snapshot = WidgetSnapshot(conversationID: id, title: "", updatedAt: date)
        let content = QuickSearchContent(snapshot: snapshot)
        #expect(content.lastTitle == WidgetSnapshot.untitledFallback)
        #expect(content.lastTitle == "Conversation sans titre")
        #expect(QuickSearchContent.conversation(id: id, title: "").lastTitle == "Conversation sans titre")
    }

    @Test("Un vrai titre n'est jamais remplacé")
    func realTitleIsKept() {
        let snapshot = WidgetSnapshot(conversationID: id, title: "  Météo à Lyon ", updatedAt: date)
        #expect(snapshot.conversation?.title == "Météo à Lyon")
        #expect(QuickSearchContent(snapshot: snapshot).lastTitle == "Météo à Lyon")
    }

    @Test("Spotlight garde son repli : displayTitle remplace encore un titre vide")
    func displayTitleStillFallsBack() {
        #expect(WidgetSnapshot.displayTitle("  ") == "Conversation sans titre")
    }

    @Test("Barre des menus (Mac) : une conversation sans titre porte le texte de remplacement")
    func menuBarUntitled() {
        #expect(MenuBarRecentConversation(id: id, title: " \n").title == "Conversation sans titre")
        #expect(MenuBarRecentConversation(id: id, title: " Recette ").title == "Recette")
    }
}
