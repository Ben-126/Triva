//
//  DictationShortcutTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission C), Q5 : ⇧⌘D « Dicter la question » sur Mac et iPad.
//

import Testing
@testable import Triva

@Suite("Dictée : raccourci clavier")
struct DictationShortcutTests {
    @Test("⇧⌘D est dans le catalogue, pour Mac et iPad, déclaré dans la barre de saisie")
    func entryExists() throws {
        let entry = try #require(TrivaShortcutCatalog.all.first { $0.id == "composer.dictate" })
        #expect(entry.title == "Dicter la question")
        #expect(entry.key == "d")
        #expect(entry.modifiers == [.command, .shift])
        #expect(entry.platforms == [.mac, .iPad])
        #expect(entry.context == .composer)
        #expect(entry.source == .view)
        #expect(entry.displayString == "⇧⌘D")
    }

    @Test("Aucun conflit avec les autres raccourcis ni avec le système")
    func noConflict() {
        #expect(TrivaShortcutCatalog.conflicts().isEmpty)
        #expect(TrivaShortcutCatalog.systemShadowing().isEmpty)
    }
}
