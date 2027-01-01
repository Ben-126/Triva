//
//  DictationFailureTests.swift
//  TrivaTests
//
//  Spec 2.7 (voix), §4.2 : textes d'erreur de la dictée et correspondance des erreurs système.
//

import Testing
import Foundation
import AVFoundation
import Speech
@testable import Triva

@Suite("Dictée : erreurs et textes")
struct DictationFailureTests {

    struct MessageCase: Sendable, CustomTestStringConvertible {
        let failure: DictationFailure
        let message: String
        var testDescription: String { "\(failure)" }
    }

    /// Textes du §4.2 de la spec, mot pour mot (validés par Ben le 2027-01-01).
    static let messageCases: [MessageCase] = [
        .init(failure: .microphoneDenied, message: "Triva n'a pas accès au micro. Tu peux l'autoriser dans Réglages."),
        .init(failure: .microphoneRestricted, message: "Le micro est bloqué sur cet appareil."),
        .init(failure: .modelDownloadFailed, message: "Pour dicter la première fois, ton appareil doit télécharger la reconnaissance vocale d'Apple. Connecte-toi à Internet puis réessaie."),
        .init(failure: .localeUnsupported, message: "La dictée n'est pas disponible dans la langue de ton appareil."),
        .init(failure: .noSpeechHeard, message: "Je n'ai rien entendu."),
        .init(failure: .microphoneBusy, message: "Le micro est utilisé par une autre app."),
        .init(failure: .anotherDictationRunning, message: "Une dictée est déjà en cours dans une autre fenêtre."),
    ]

    @Test("Chaque texte de la spec est repris tel quel", arguments: messageCases)
    func specMessages(_ testCase: MessageCase) {
        #expect(testCase.failure.message == testCase.message)
    }

    @Test("Aucune erreur n'a un texte vide, et tous les textes sont différents")
    func messagesAreFilledAndDistinct() {
        let messages = DictationFailure.allCases.map(\.message)
        #expect(messages.allSatisfy { !$0.isEmpty })
        #expect(Set(messages).count == messages.count)
    }

    @Test("Seul un refus d'accès propose le lien vers Réglages", arguments: DictationFailure.allCases)
    func settingsLinkOnlyWhenUserCanFixIt(_ failure: DictationFailure) {
        let expected = failure == .microphoneDenied || failure == .speechRecognitionDenied
        #expect(failure.offersSettingsLink == expected)
    }

    // MARK: - Erreurs du système

    struct CodeCase: Sendable, CustomTestStringConvertible {
        let code: Int
        let expected: DictationFailure
        var testDescription: String { "\(code) -> \(expected)" }
    }

    static let speechCodes: [CodeCase] = [
        .init(code: SFSpeechError.Code.insufficientResources.rawValue, expected: .anotherDictationRunning),
        .init(code: SFSpeechError.Code.cannotConfigureAudioSystem.rawValue, expected: .microphoneBusy),
        .init(code: SFSpeechError.Code.noModel.rawValue, expected: .modelDownloadFailed),
        .init(code: SFSpeechError.Code.assetLocaleNotAllocated.rawValue, expected: .modelDownloadFailed),
        .init(code: SFSpeechError.Code.cannotAllocateUnsupportedLocale.rawValue, expected: .localeUnsupported),
        .init(code: SFSpeechError.Code.tooManyAssetLocalesAllocated.rawValue, expected: .unknown),
        .init(code: SFSpeechError.Code.moduleOutputFailed.rawValue, expected: .unknown),
    ]

    @Test("Les codes de reconnaissance vocale donnent la bonne erreur", arguments: speechCodes)
    func speechErrorCodes(_ testCase: CodeCase) {
        let error = NSError(domain: SFSpeechErrorDomain, code: testCase.code)
        #expect(DictationFailure.from(error) == testCase.expected)
    }

    @Test("Un micro pris par une autre app donne « micro utilisé »")
    func captureDeviceInUse() {
        let error = NSError(domain: AVFoundationErrorDomain, code: AVError.Code.deviceInUseByAnotherApplication.rawValue)
        #expect(DictationFailure.from(error) == .microphoneBusy)
    }

    @Test("Un refus d'autorisation de capture donne « micro refusé »")
    func captureNotAuthorized() {
        let error = NSError(domain: AVFoundationErrorDomain, code: AVError.Code.applicationIsNotAuthorizedToUseDevice.rawValue)
        #expect(DictationFailure.from(error) == .microphoneDenied)
    }

    @Test("Une erreur d'un autre domaine reste « inconnue »")
    func foreignDomain() {
        #expect(DictationFailure.from(NSError(domain: "autre", code: 1)) == .unknown)
        #expect(DictationFailure.from(CancellationError()) == .unknown)
    }

    @Test("Une DictationFailure lancée est reprise telle quelle")
    func failureRoundTrip() {
        #expect(DictationFailure.from(DictationFailure.noSpeechHeard) == .noSpeechHeard)
    }

    @Test("Un échec de téléchargement devient « modèle à télécharger », sauf s'il est déjà typé")
    func downloadErrors() {
        #expect(DictationFailure.fromDownload(URLError(.notConnectedToInternet)) == .modelDownloadFailed)
        #expect(DictationFailure.fromDownload(NSError(domain: "autre", code: 1)) == .modelDownloadFailed)
        #expect(DictationFailure.fromDownload(DictationFailure.localeUnsupported) == .localeUnsupported)
    }
}
