//
//  AutoReadPolicyTests.swift
//  TrivaTests
//
//  Chantier 2.7 (mission B) : quand une réponse est lue toute seule. Seulement si le réglage est allumé, la question
//  a été dictée, la réponse est terminée, VoiceOver est éteint et l'app est au premier plan. Logique pure.
//

import Foundation
import Testing
@testable import Triva

@Suite("Lecture automatique")
@MainActor
struct AutoReadPolicyTests {
    typealias Status = ChatViewModel.Message.Status

    @Test("Tout est réuni : la réponse est lue")
    func readsWhenEverythingMatches() {
        #expect(AutoReadPolicy.shouldRead(setting: true, wasDictated: true, status: .completed,
                                          isVoiceOverRunning: false, isSceneActive: true))
    }

    @Test("Réglage éteint (valeur par défaut) : jamais lue")
    func settingOff() {
        #expect(!AutoReadPolicy.shouldRead(setting: false, wasDictated: true, status: .completed,
                                           isVoiceOverRunning: false, isSceneActive: true))
    }

    @Test("Question tapée : jamais lue")
    func typedQuestion() {
        #expect(!AutoReadPolicy.shouldRead(setting: true, wasDictated: false, status: .completed,
                                           isVoiceOverRunning: false, isSceneActive: true))
    }

    @Test("Seul le statut « terminée » déclenche la lecture", arguments: [
        (Status.streaming, false),
        (Status.completed, true),
        (Status.failed, false),
        (Status.interrupted, false),
        (Status.noReliableSources, false)
    ])
    func onlyCompletedStatus(status: Status, expected: Bool) {
        #expect(AutoReadPolicy.shouldRead(setting: true, wasDictated: true, status: status,
                                          isVoiceOverRunning: false, isSceneActive: true) == expected)
    }

    @Test("VoiceOver actif : rien n'est lu (VoiceOver lit déjà)")
    func voiceOverRunning() {
        #expect(!AutoReadPolicy.shouldRead(setting: true, wasDictated: true, status: .completed,
                                           isVoiceOverRunning: true, isSceneActive: true))
    }

    @Test("App passée en arrière-plan : rien n'est lu")
    func sceneNotActive() {
        #expect(!AutoReadPolicy.shouldRead(setting: true, wasDictated: true, status: .completed,
                                           isVoiceOverRunning: false, isSceneActive: false))
    }

    @Test("Une seule condition manquante suffit à bloquer, sur les 32 combinaisons")
    func exhaustiveCombinations() {
        let statuses: [Status] = [.streaming, .completed]
        var readCount = 0
        for setting in [false, true] {
            for dictated in [false, true] {
                for status in statuses {
                    for voiceOver in [false, true] {
                        for active in [false, true] {
                            let result = AutoReadPolicy.shouldRead(
                                setting: setting, wasDictated: dictated, status: status,
                                isVoiceOverRunning: voiceOver, isSceneActive: active)
                            let expected = setting && dictated && status == .completed && !voiceOver && active
                            #expect(result == expected)
                            if result { readCount += 1 }
                        }
                    }
                }
            }
        }
        #expect(readCount == 1)
    }
}
