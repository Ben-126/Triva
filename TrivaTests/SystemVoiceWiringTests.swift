//
//  SystemVoiceWiringTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission E) : branchement système de la voix. « Question à la voix » (Centre de contrôle, bouton Action,
//  Siri, Raccourcis) ouvre une recherche neuve ET démarre la dictée ; rien n'est envoyé, aucune URL ne peut ouvrir le micro.
//
//  AUCUN test n'ouvre le vrai micro : la fenêtre reçoit un démarreur factice (`dictationStarter`), et les tests
//  d'inbox / de lanceur ne touchent à aucune dictée.
//

import Foundation
import Testing
@testable import Triva

private struct WiringKeyStore: APIKeyStoring {
    func apiKey(account: String) throws -> String? { nil }
    func save(apiKey: String, account: String) throws {}
    func deleteAPIKey(account: String) throws {}
}

@MainActor
private func wiringStores() throws -> TrivaSharedStores {
    let userDefaults = try #require(TestDefaults.suite(named: "test.voiceWiring.\(UUID().uuidString)"))
    return TrivaSharedStores(
        userDefaults: userDefaults,
        container: try TrivaModelContainer.makeInMemory(),
        isHistoryStorageVolatile: false,
        searchInstances: CustomInstanceStore(defaultInstances: [URL(string: "https://searx.example")!], userDefaults: userDefaults),
        keyStore: WiringKeyStore()
    )
}

/// Fenêtre dont le moteur cloud est prêt (fournisseur choisi, accord donné) : `setupRequirement == nil`.
/// Le démarreur de dictée est un FAUX qui compte les appels : le vrai ouvrirait le micro.
@MainActor
private func wiringWindow(ready: Bool = true) throws -> (TrivaRootCoordinator, Recorder) {
    let stores = try wiringStores()
    if ready {
        stores.cloudSelection.selection = CloudProviderSelection(providerID: "openai", model: "gpt-test")
        stores.cloudConsent.grant(providerID: "openai")
    }
    let window = TrivaRootCoordinator(engine: .cloudBYOK, stores: stores, windowRegistry: WindowConversationRegistry())
    let recorder = Recorder()
    window.dictationStarter = { _ in recorder.count += 1 }
    return (window, recorder)
}

@MainActor
private final class Recorder {
    var count = 0
}

// MARK: - Règle pure

@Suite("Voix système : règle de démarrage")
struct SystemVoiceLaunchTests {
    @Test("Démarre seulement pour `.voice`, drapeau allumé et moteur prêt",
          arguments: [
            (ComposerEntryKind.voice, true, true, true),
            (.voice, false, true, false),
            (.voice, true, false, false),
            (.voice, false, false, false),
            (.keyboard, true, true, false),
            (.keyboard, false, false, false),
          ])
    func decision(kind: ComposerEntryKind, flag: Bool, ready: Bool, expected: Bool) {
        #expect(SystemVoiceLaunch.shouldStartDictation(for: kind, voiceEnabled: flag, setupReady: ready) == expected)
    }

    @Test("Le drapeau de l'app est allumé (mission E) : le micro est branché")
    func flagIsOn() {
        #expect(TrivaFeatureFlags.voiceInput == true)
    }
}

// MARK: - Fenêtre (iPhone, iPad)

@MainActor
@Suite("Voix système : route dans la fenêtre")
struct SystemVoiceRouteTests {
    @Test("`.newQuestion(.voice)` : recherche neuve (+1), dictée démarrée UNE fois, rien n'est envoyé")
    func voiceStartsDictation() throws {
        let (window, recorder) = try wiringWindow()
        window.selection = .library
        window.session.ensureChatViewModel()
        let chat = try #require(window.session.chatViewModel)
        let before = chat.userNewConversationCount

        let outcome = window.apply(.newQuestion(.voice))

        #expect(outcome == .newQuestion)
        #expect(window.selection == .search)
        #expect(chat.userNewConversationCount == before + 1)
        #expect(recorder.count == 1)
        #expect(chat.messages.isEmpty)
        #expect(!chat.isGenerating)
        #expect(chat.pendingConsent == nil)
    }

    @Test("`.newQuestion(.voice)` : le clavier ne s'ouvre pas par-dessus « Je t'écoute… »")
    func voiceDoesNotRaiseKeyboard() throws {
        let (window, _) = try wiringWindow()
        window.session.ensureChatViewModel()
        let chat = try #require(window.session.chatViewModel)

        window.apply(.newQuestion(.voice))

        #expect(chat.hasPendingFocusRequest == false)
    }

    @Test("`.newQuestion(.keyboard)` : clavier demandé, aucune dictée")
    func keyboardStartsNothing() throws {
        let (window, recorder) = try wiringWindow()
        window.session.ensureChatViewModel()
        let chat = try #require(window.session.chatViewModel)

        window.apply(.newQuestion(.keyboard))

        #expect(recorder.count == 0)
        #expect(chat.consumePendingFocusRequest() == true)
    }

    @Test("Moteur pas prêt : la recherche s'ouvre, le clavier est demandé, la dictée ne démarre pas (le brouillon serait invisible)")
    func voiceWithoutEngineOpensKeyboardOnly() throws {
        let (window, recorder) = try wiringWindow(ready: false)
        #expect(window.session.setupRequirement != nil)
        window.session.ensureChatViewModel()
        let chat = try #require(window.session.chatViewModel)
        let before = chat.userNewConversationCount

        let outcome = window.apply(.newQuestion(.voice))

        #expect(outcome == .newQuestion)
        #expect(chat.userNewConversationCount == before + 1)
        #expect(recorder.count == 0)
        #expect(chat.consumePendingFocusRequest() == true)
    }

    @Test("Une route `.draft` ou `.conversation` ne démarre jamais la dictée")
    func otherRoutesNeverStartDictation() throws {
        let (window, recorder) = try wiringWindow()
        window.apply(.draft("Une question"))
        window.apply(.conversation(UUID()))
        #expect(recorder.count == 0)
    }

    @Test("Une fenêtre neuve n'écoute pas : le micro ne s'ouvre que sur une demande explicite")
    func newWindowIsIdle() throws {
        let stores = try wiringStores()
        let window = TrivaRootCoordinator(engine: .cloudBYOK, stores: stores, windowRegistry: WindowConversationRegistry())
        #expect(window.session.dictation.state == .idle)
    }
}

// MARK: - Mac : boîte d'entrée, lanceur, centre de routes

@MainActor
@Suite("Voix système : Mac, demande de dictée d'une fenêtre neuve")
struct SystemVoiceMacTests {
    @Test("Inbox : la demande est rendue UNE fois, pour son identifiant seulement")
    func inboxTakeOnce() {
        let inbox = ExternalQueryInbox()
        let id = UUID()
        inbox.noteDictationRequested(id)
        #expect(inbox.takeDictationRequest(UUID()) == false)
        #expect(inbox.takeDictationRequest(id) == true)
        #expect(inbox.takeDictationRequest(id) == false)
    }

    @Test("Inbox : une demande trop ancienne (fenêtre restaurée plus tard) est ignorée")
    func inboxLifetime() {
        let inbox = ExternalQueryInbox()
        let id = UUID()
        let start = Date(timeIntervalSince1970: 1_000_000)
        inbox.noteDictationRequested(id, at: start)
        #expect(inbox.takeDictationRequest(id, at: start.addingTimeInterval(ExternalQueryInbox.requestLifetime + 1)) == false)
    }

    @Test("Inbox : la capacité est bornée, les plus anciennes sont oubliées ; « tout effacer » les vide")
    func inboxBoundedAndErasable() {
        let inbox = ExternalQueryInbox(capacity: 2)
        let ids = (0..<3).map { _ in UUID() }
        ids.forEach { inbox.noteDictationRequested($0) }
        #expect(inbox.takeDictationRequest(ids[0]) == false)
        #expect(inbox.takeDictationRequest(ids[1]) == true)
        inbox.noteDictationRequested(ids[2])
        inbox.discardAll()
        #expect(inbox.takeDictationRequest(ids[2]) == false)
    }

    @Test("Lanceur : `requestNewSearch(startDictation: true)` note la demande pour la fenêtre neuve")
    func launcherNotesDictation() throws {
        let launcher = ExternalSearchLauncher()
        launcher.requestNewSearch(startDictation: true)
        let target = try #require(launcher.drain().first)
        guard case .newSearch(let id) = target else {
            Issue.record("Cible inattendue : \(target)")
            return
        }
        #expect(launcher.inbox.takeDictationRequest(id) == true)
    }

    @Test("Lanceur : sans l'option (barre des menus, Dock), aucune dictée n'est demandée")
    func launcherDefaultNoDictation() throws {
        let launcher = ExternalSearchLauncher()
        launcher.requestNewSearch()
        let target = try #require(launcher.drain().first)
        guard case .newSearch(let id) = target else {
            Issue.record("Cible inattendue : \(target)")
            return
        }
        #expect(launcher.inbox.takeDictationRequest(id) == false)
    }

    @Test("Centre de routes (Mac) : `.voice` demande une fenêtre neuve avec dictée, `.keyboard` sans")
    func centerForwardsVoice() throws {
        let launcher = ExternalSearchLauncher()
        let center = SystemRouteCenter(windowLauncher: launcher)

        center.submit(.newQuestion(.voice))
        let voiceTarget = try #require(launcher.drain().first)
        guard case .newSearch(let voiceID) = voiceTarget else {
            Issue.record("Cible inattendue : \(voiceTarget)")
            return
        }
        #expect(launcher.inbox.takeDictationRequest(voiceID) == true)
    }

    @Test("Centre de routes (Mac) : `.keyboard` ne demande aucune dictée")
    func centerForwardsKeyboard() throws {
        let launcher = ExternalSearchLauncher()
        let center = SystemRouteCenter(windowLauncher: launcher)
        center.submit(.newQuestion(.keyboard))
        let target = try #require(launcher.drain().first)
        guard case .newSearch(let id) = target else {
            Issue.record("Cible inattendue : \(target)")
            return
        }
        #expect(launcher.inbox.takeDictationRequest(id) == false)
    }

    @Test("Fenêtre neuve : la demande démarre la dictée une fois, et seulement pour sa cible")
    func windowStartsDictationForItsTarget() throws {
        let (window, recorder) = try wiringWindow()
        let inbox = ExternalQueryInbox()
        let target = TrivaWindowTarget.freshSearch()
        guard case .newSearch(let id) = target else { return }
        inbox.noteDictationRequested(id)
        window.restoreWindowTarget(target, externalInbox: inbox)

        #expect(window.startDictationIfRequested(from: inbox) == true)
        #expect(recorder.count == 1)
        #expect(window.startDictationIfRequested(from: inbox) == false)
        #expect(recorder.count == 1)
    }

    @Test("Fenêtre restaurée au relancement (identifiant sans demande) : le micro ne s'ouvre jamais tout seul")
    func restoredWindowNeverStartsDictation() throws {
        let (window, recorder) = try wiringWindow()
        let inbox = ExternalQueryInbox()
        window.restoreWindowTarget(.freshSearch(), externalInbox: inbox)
        #expect(window.startDictationIfRequested(from: inbox) == false)
        #expect(window.startDictationIfRequested(from: nil) == false)
        #expect(recorder.count == 0)
    }

    @Test("Fenêtre sans moteur prêt : la demande est consommée, la dictée ne démarre pas")
    func windowWithoutEngineDoesNotStart() throws {
        let (window, recorder) = try wiringWindow(ready: false)
        let inbox = ExternalQueryInbox()
        let target = TrivaWindowTarget.freshSearch()
        guard case .newSearch(let id) = target else { return }
        inbox.noteDictationRequested(id)
        window.restoreWindowTarget(target, externalInbox: inbox)

        #expect(window.startDictationIfRequested(from: inbox) == false)
        #expect(recorder.count == 0)
        #expect(inbox.takeDictationRequest(id) == false)
    }
}

// MARK: - Intent, URL, raccourcis

@Suite("Voix système : intent, URL et raccourcis")
struct SystemVoiceIntentTests {
    @Test("`ComposerEntryAppEnum.voice` existe et se traduit en `.voice`")
    func voiceCase() {
        #expect(ComposerEntryAppEnum.allCases == [.keyboard, .voice])
        #expect(ComposerEntryAppEnum.voice.kind == .voice)
        #expect(ComposerEntryAppEnum.keyboard.kind == .keyboard)
        #expect(ComposerEntryAppEnum(rawValue: "voice") == .voice)
    }

    @Test("Les deux modes ont un titre affiché")
    func displayRepresentations() {
        let titles = ComposerEntryAppEnum.caseDisplayRepresentations
        #expect(titles[.keyboard] != nil)
        #expect(titles[.voice] != nil)
    }

    @MainActor
    @Test("L'intent « voix » garde sa cible, sans envoyer de question")
    func intentTarget() {
        #expect(OpenComposerIntent(target: .voice).target == .voice)
        #expect(OpenComposerIntent().target == .keyboard)
    }

    @Test("Aucune URL `triva://` ne peut ouvrir le micro")
    func voiceHasNoURL() {
        #expect(TrivaURLRoute.url(for: .newQuestion(.voice)) == nil)
    }
}
