//
//  DictationController.swift
//  Triva
//
//  Chantier 2.7 (mission C), spec §2 : le contrôleur de dictée d'UNE fenêtre (détenu par `SearchSession`). Il enchaîne
//  autorisation du micro, langue de l'appareil, préparation du modèle, écoute ; écrit le texte reconnu dans le brouillon
//  de la session ; applique la fin automatique. Il n'ENVOIE JAMAIS la question (décision de Ben, 26/11).
//
//  - La machine d'états (`DictationMachine`), la fusion du texte et la politique de fin viennent de la mission A.
//  - Aucun texte dicté n'est journalisé, aucun audio n'est écrit.
//  - Le temps est injecté (`now`, `sleep`) : les tests avancent une horloge manuelle.
//  - Chaque démarrage porte un numéro de génération : une tâche périmée (arrêt puis relance rapides) ne touche plus à rien.
//

import Foundation
import Observation
import SwiftUI

@Observable
final class DictationController {

    typealias Sleep = @MainActor (Duration) async throws -> Void

    /// Revue R : délai maximal entre « Arrêter la dictée » et la fin des derniers résultats. Au-delà, on coupe en gardant
    /// le texte : sinon l'état « finishing » pouvait rester pour toujours (bouton sans effet, envoi désactivé).
    /// Plus long que la finalisation bornée du transcripteur système, pour lui laisser finir proprement.
    nonisolated static let finishingTimeout: Duration = SystemSpeechTranscriber.finalizeTimeout + .seconds(2)

    /// Ce que `beginSend` retient avant un envoi, pour que `endSend` sache s'il s'agit d'une question dictée.
    struct SendTicket: Equatable {
        let wasDictated: Bool
        let lastMessageID: UUID?
    }

    private(set) var state: DictationState = .idle
    /// Le brouillon contient du texte dicté (même retouché ensuite). Vidé : redevient « tapé ».
    private(set) var draftWasDictated = false
    /// Réponse (identifiant du message) d'une question dictée qu'il faudra peut-être lire. En mémoire seulement, jamais dans
    /// SwiftData. Tenu ici et non dans `SearchSession` : `ChatView` ne voit que ce contrôleur (écart à la spec, noté au rapport).
    private(set) var pendingSpokenQuestion: UUID?

    var isActive: Bool { state.isActive }

    @ObservationIgnored private let draft: SearchDraft
    @ObservationIgnored private let transcriberFactory: @MainActor () -> any SpeechTranscribing
    @ObservationIgnored private let microphone: any MicrophonePermissionProviding
    @ObservationIgnored private let localeResolver: DictationLocaleResolver
    @ObservationIgnored private let coordinatorOverride: VoiceCoordinator?
    @ObservationIgnored private let now: @MainActor () -> ContinuousClock.Instant
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private let announce: @MainActor (String) -> Void

    @ObservationIgnored private var transcriber: (any SpeechTranscribing)?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var merger = DictationDraftMerger(base: "")
    @ObservationIgnored private var policy: DictationEndpointPolicy?
    /// Dernier texte écrit par le contrôleur : s'il diffère du brouillon, l'utilisateur a retouché.
    @ObservationIgnored private var lastWrittenText: String?

    /// `coordinator` : `nil` = `VoiceCoordinator.shared` (pas de valeur par défaut évaluée hors du main actor).
    init(
        draft: SearchDraft,
        transcriberFactory: (@MainActor () -> any SpeechTranscribing)? = nil,
        microphone: (any MicrophonePermissionProviding)? = nil,
        localeResolver: DictationLocaleResolver? = nil,
        coordinator: VoiceCoordinator? = nil,
        now: (@MainActor () -> ContinuousClock.Instant)? = nil,
        sleep: Sleep? = nil,
        announce: (@MainActor (String) -> Void)? = nil
    ) {
        self.draft = draft
        self.transcriberFactory = transcriberFactory ?? { SystemSpeechTranscriber() }
        self.microphone = microphone ?? SystemMicrophonePermission()
        self.localeResolver = localeResolver ?? .device()
        self.coordinatorOverride = coordinator
        self.now = now ?? { ContinuousClock.now }
        self.sleep = sleep ?? { try await Task.sleep(for: $0) }
        self.announce = announce ?? { AccessibilityNotification.Announcement($0).post() }
    }

    private var coordinator: VoiceCoordinator { coordinatorOverride ?? .shared }

    // MARK: - Ordres de l'interface

    /// Touche micro (ou ⇧⌘D) : démarre, sauf si une dictée est déjà en cours. Le texte déjà tapé est gardé.
    func start() {
        guard !state.isActive else { return }
        coordinator.register(self)
        coordinator.microphoneWillOpen(by: self)
        generation += 1
        let run = generation
        let transcriber = transcriberFactory()
        self.transcriber = transcriber
        apply(.startRequested)
        runTask = Task { await self.run(transcriber, generation: run) }
    }

    /// Bouton Action, Siri, « Question à la voix » (mission E) : même chemin que le bouton. L'invite système s'affiche
    /// à ce moment-là si l'autorisation n'a jamais été donnée.
    func startFromSystem() {
        start()
    }

    /// Termine proprement : les derniers résultats du système sont encore écrits dans le brouillon.
    func stop() {
        switch state {
        case .requestingPermission, .preparingModel:
            abandonPreparation()
        case .listening:
            apply(.stopRequested)
            armFinishingDeadline()
            let transcriber = transcriber
            Task { await transcriber?.stop() }
        case .idle, .finishing, .failed:
            // `.finishing` : un second arrêt (arrière-plan de l'app ET de la scène, autre fenêtre…) ne coupe pas la
            // finalisation en cours ; l'échéance `finishingTimeout` garantit qu'elle ne dure pas (revue R).
            break
        }
    }

    /// « Retour » dans le champ pendant la dictée : l'arrête, n'envoie rien. `true` si une dictée était en cours.
    @discardableResult
    func stopIfActive() -> Bool {
        guard state.isActive else { return false }
        stop()
        return true
    }

    /// La scène passe en arrière-plan (iPhone, iPad) : lecture en pause, dictée arrêtée en gardant le texte.
    func sceneEnteredBackground() {
        coordinator.sceneEnteredBackground(for: self)
    }

    /// Coupe tout tout de suite (le texte déjà reconnu est gardé).
    func cancel() {
        guard state.isActive else { return }
        let transcriber = transcriber
        endRun()
        state = .idle
        Task { await transcriber?.cancel() }
    }

    /// Fin de la session (changement de moteur, fenêtre fermée) : le micro ne doit jamais rester ouvert.
    func tearDown() {
        let transcriber = transcriber
        endRun()
        state = .idle
        guard transcriber != nil else { return }
        Task { await transcriber?.cancel() }
    }

    // MARK: - Brouillon

    /// Appelé par la vue à chaque changement du brouillon.
    func draftTextDidChange(_ text: String) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draftWasDictated = false }
        // Une erreur affichée disparaît quand l'utilisateur écrit, pas quand le contrôleur écrit lui-même.
        if state.failure != nil, text != lastWrittenText { apply(.dismissed) }
    }

    // MARK: - Envoi et lecture automatique

    /// Avant un envoi : retient si le brouillon est dicté et le dernier message connu.
    func beginSend(lastMessageID: UUID?) -> SendTicket {
        SendTicket(wasDictated: draftWasDictated, lastMessageID: lastMessageID)
    }

    /// Après un envoi : si un NOUVEAU message de réponse est apparu et que la question était dictée, on retient sa
    /// réponse pour la lecture automatique. Un envoi sans nouveau message (ignoré) ne change rien.
    func endSend(_ ticket: SendTicket, lastMessageID: UUID?, lastIsAssistant: Bool) {
        guard let lastMessageID, lastMessageID != ticket.lastMessageID, lastIsAssistant else { return }
        draftWasDictated = false
        pendingSpokenQuestion = ticket.wasDictated ? lastMessageID : nil
    }

    func beginSend(in viewModel: ChatViewModel) -> SendTicket {
        beginSend(lastMessageID: viewModel.messages.last?.id)
    }

    /// `ticket` est `nil` quand aucune dictée n'est branchée (aperçus) : rien à faire.
    func endSend(_ ticket: SendTicket?, in viewModel: ChatViewModel) {
        guard let ticket, let last = viewModel.messages.last else { return }
        endSend(ticket, lastMessageID: last.id, lastIsAssistant: last.role == .assistant)
    }

    func clearPendingSpokenQuestion() {
        pendingSpokenQuestion = nil
    }

    // MARK: - Déroulement

    private func run(_ transcriber: any SpeechTranscribing, generation run: Int) async {
        do {
            try await VoicePermissions.ensureAccess(microphone: microphone)
            guard isCurrent(run) else { return }
            apply(.permissionGranted)
            let locale = try await localeResolver.resolve()
            guard isCurrent(run) else { return }
            if try await transcriber.prepare(locale: locale) == .modelDownloadRequired {
                try await transcriber.installModel { [weak self] fraction in
                    Task { @MainActor in
                        guard let self, self.isCurrent(run) else { return }
                        self.apply(.modelProgress(fraction))
                    }
                }
            }
            guard isCurrent(run) else { return }
            apply(.modelReady)
            let stream = try await transcriber.transcribe()
            guard isCurrent(run) else {
                // Arrêtée pendant l'ouverture : l'annulation a pu passer AVANT que le micro s'ouvre ; on le referme.
                await transcriber.cancel()
                return
            }
            beginListening()
            for try await chunk in stream {
                guard isCurrent(run) else { return }
                handle(chunk)
            }
            guard isCurrent(run) else { return }
            finishListening()
        } catch {
            guard isCurrent(run), !(error is CancellationError) else { return }
            fail(error, transcriber: transcriber)
        }
    }

    private func isCurrent(_ run: Int) -> Bool { run == generation }

    private func beginListening() {
        merger = DictationDraftMerger(base: draft.text)
        lastWrittenText = draft.text
        policy = DictationEndpointPolicy(startedAt: now())
        armWatchdog()
    }

    private func handle(_ chunk: DictationChunk) {
        if draft.text != lastWrittenText { merger = merger.rebased(onEditedText: draft.text) }
        merger = merger.applying(chunk)
        let text = merger.text
        draft.text = text
        lastWrittenText = text
        if !merger.dictatedText.isEmpty { draftWasDictated = true }
        apply(.partialText(chunk.isFinal ? "" : chunk.text))
        guard let current = policy else { return }
        let updated = current.recordingResult(text: chunk.text, at: now())
        if updated != current {
            policy = updated
            armWatchdog()
        }
    }

    private func finishListening() {
        let wasListening = state.isListening || state == .finishing
        endRun()
        apply(.finished)
        if wasListening, state == .idle { announce(DictationPresentation.finishedAnnouncement) }
    }

    private func fail(_ error: any Error, transcriber: any SpeechTranscribing) {
        let failure = (error as? DictationFailure) ?? DictationFailure.from(error)
        endRun()
        apply(.failed(failure))
        if case .failed = state { announce(failure.message) }
        Task { await transcriber.cancel() }
    }

    private func abandonPreparation() {
        let transcriber = transcriber
        endRun()
        apply(.stopRequested)
        Task { await transcriber?.cancel() }
    }

    /// Arrête les tâches de cette dictée ; une tâche périmée ne touchera plus à l'état.
    private func endRun() {
        generation += 1
        runTask?.cancel()
        runTask = nil
        watchdog?.cancel()
        watchdog = nil
        policy = nil
    }

    private func apply(_ event: DictationEvent) {
        let next = DictationMachine.next(state, event)
        if next != state { state = next }
    }

    // MARK: - Fin automatique

    private func armWatchdog() {
        watchdog?.cancel()
        let run = generation
        let sleep = sleep
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isCurrent(run), let policy = self.policy else { return }
                let instant = self.now()
                if case .stop(let reason) = policy.decision(at: instant) {
                    self.endpointReached(reason, run: run)
                    return
                }
                let wait = max(policy.timeUntilNextDecision(at: instant), .milliseconds(50))
                do { try await sleep(wait) } catch { return }
            }
        }
    }

    private func endpointReached(_ reason: DictationEndpointReason, run: Int) {
        guard isCurrent(run) else { return }
        apply(.endpointReached(reason))
        watchdog = nil
        let transcriber = transcriber
        if reason == .noSpeech {
            // Rien à garder : on coupe tout, l'erreur reste affichée.
            endRun()
            if case .failed(let failure) = state { announce(failure.message) }
            Task { await transcriber?.cancel() }
        } else {
            armFinishingDeadline()
            Task { await transcriber?.stop() }
        }
    }

    /// Revue R : si les derniers résultats n'arrivent pas dans `finishingTimeout`, la dictée est coupée en gardant le
    /// texte. Remplace la surveillance de fin automatique (devenue inutile une fois l'arrêt demandé).
    private func armFinishingDeadline() {
        watchdog?.cancel()
        let run = generation
        let sleep = sleep
        watchdog = Task { [weak self] in
            do { try await sleep(Self.finishingTimeout) } catch { return }
            guard let self, self.isCurrent(run), self.state == .finishing else { return }
            self.cancel()
        }
    }
}
