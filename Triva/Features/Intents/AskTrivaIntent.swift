//
//  AskTrivaIntent.swift
//  Triva
//
//  Chantier 2.1 (mission B) : « Poser une question à Triva » (Siri, Raccourcis). Cherche, lit, rédige SANS fenêtre
//  (une session propre : `HeadlessQuestionSetup`), range la conversation dans l'historique et rend la réponse.
//
//  L'envoi à une IA cloud sans accord est impossible : la politique s'arrête avant de bâtir un lanceur, le lanceur
//  vérifie encore avant d'envoyer, et le fournisseur lui-même refuse sans accord.
//

import AppIntents
import Foundation

/// Message lu ou affiché quand la question ne peut pas aboutir (Siri, Raccourcis).
nonisolated enum AskTrivaError: Error, CustomLocalizedStringResourceConvertible {
    case message(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .message(let text): LocalizedStringResource(stringLiteral: text)
        }
    }
}

struct AskTrivaIntent: LongRunningIntent, CancellableIntent {
    static var title: LocalizedStringResource { LocalizedStringResource("Poser une question à Triva", comment: "Titre de l'action Raccourcis et Siri qui pose une question à Triva et rend sa réponse. Verbe à l'infinitif. « Triva » est le nom de l'app : ne pas le traduire.") }
    static var description: IntentDescription {
        IntentDescription(LocalizedStringResource("Pose une question à Triva et rend sa réponse, avec ses sources.", comment: "Description de l'action Raccourcis « Poser une question à Triva », affichée dans l'app Raccourcis. Tutoiement. « Triva » est le nom de l'app : ne pas le traduire."))
    }

    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(
        title: LocalizedStringResource("Question", comment: "Nom commun (pas un verbe) : le texte posé à Triva. Trois usages : paramètre de l'action « Poser une question à Triva », premier mot lu par VoiceOver sur la bulle de la question de l'utilisateur, propriété d'une réponse de Triva dans Raccourcis."),
        requestValueDialog: IntentDialog(LocalizedStringResource("Quelle est ta question ?", comment: "Question posée par Siri pour demander le texte de la question à poser à Triva. Tutoiement."))
    )
    var question: String

    @Parameter(title: LocalizedStringResource("Mode de réponse", comment: "Manière dont Triva répond : Rapide, Approfondie ou Fiable. Trois usages : nom du paramètre dans les Réglages, nom du sélecteur de la barre de saisie (titre de sa liste et libellé VoiceOver), nom du type de choix dans Raccourcis."))
    var mode: ResponseModeAppEnum?

    @Dependency var services: TrivaAppServices

    init() {}

    init(question: String, mode: ResponseModeAppEnum? = nil) {
        self.question = question
        self.mode = mode
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<TrivaAnswerEntity> & ProvidesDialog {
        // `progress` n'est lisible que dans `perform()` (la doc d'Apple : « l'utiliser ailleurs plante ») : on le lit
        // ICI, une seule fois, et c'est cet objet que la suite reçoit. Jamais relu dans une fermeture ni plus loin.
        let progress = progress
        let setup = services.prepareHeadlessQuestion(responseMode: mode?.mode, question: question)
        guard case .run(let execution) = setup.decision, let runner = setup.runner else {
            throw try await stopBeforeSending(for: setup.decision)
        }
        let outcome = try await runInBackground(runner, execution: execution, progress: progress)
        return try await result(for: outcome)
    }

    // MARK: - Exécution

    /// Marque que le travail a commencé dans `performBackgroundTask` (isolé au main actor : partageable avec la
    /// fermeture, qui s'exécute ailleurs).
    @MainActor
    private final class StartFlag {
        var isSet = false
    }

    /// Temps d'exécution prolongé ; le GPU est demandé seulement pour un modèle local sur iPhone ou iPad, et seulement
    /// si l'app est active : sinon la question passe d'office au premier plan (`mustStartInForeground`). Si le
    /// système refuse de lancer le travail en arrière-plan (GPU non accordé), on continue au premier plan quand il
    /// l'autorise (`HeadlessForegroundFallback`).
    @MainActor
    private func runInBackground(
        _ runner: HeadlessQuestionRunner,
        execution: HeadlessExecution,
        progress: Progress
    ) async throws -> HeadlessQuestionOutcome {
        if HeadlessForegroundFallback.mustStartInForeground(execution: execution, gpuPhase: LocalGPUGate.shared.phase) {
            guard systemContext.currentMode.canContinueInForeground else {
                throw AskTrivaError.message(HeadlessForegroundFallback.currentRefusalMessage)
            }
            return try await runInForeground(runner, progress: progress)
        }
        let options: LongRunningTaskOptions = execution == .backgroundWithGPU ? [.requiresGPU] : []
        let question = question
        let started = StartFlag()
        do {
            return try await performBackgroundTask(options: options) { @Sendable in
                await MainActor.run { started.isSet = true }
                progress.totalUnitCount = HeadlessProgressMeter.displayedTotalUnits
                return await runner.run(question: question) { Self.report($0, to: progress) }
            } onCancel: { _ in
                Task { @MainActor in runner.cancel() }
            }
        } catch {
            let wasCancelled = Task.isCancelled || error is CancellationError
            let canContinue = systemContext.currentMode.canContinueInForeground
            guard HeadlessForegroundFallback.shouldContinueInForeground(
                execution: execution, operationStarted: started.isSet,
                wasCancelled: wasCancelled, canContinueInForeground: canContinue
            ) else {
                // Le GPU était demandé et le travail n'a jamais commencé : le système a refusé, on le dit clairement.
                if execution == .backgroundWithGPU, !started.isSet, !wasCancelled {
                    throw AskTrivaError.message(HeadlessForegroundFallback.currentRefusalMessage)
                }
                throw error
            }
            return try await runInForeground(runner, progress: progress)
        }
    }

    /// Triva passe au premier plan (le GPU y est accordé) et pose la question sans `performBackgroundTask`.
    @MainActor
    private func runInForeground(_ runner: HeadlessQuestionRunner, progress: Progress) async throws -> HeadlessQuestionOutcome {
        do {
            try await continueInForeground(
                IntentDialog(LocalizedStringResource(stringLiteral: HeadlessForegroundFallback.dialog)),
                alwaysConfirm: false
            )
        } catch {
            throw AskTrivaError.message(HeadlessForegroundFallback.currentRefusalMessage)
        }
        progress.totalUnitCount = HeadlessProgressMeter.displayedTotalUnits
        let question = question
        return await runner.run(question: question) { Self.report($0, to: progress) }
    }

    private static func report(_ update: HeadlessProgressUpdate, to progress: Progress) {
        let percent = HeadlessProgressMeter.displayedUnits(forCompletedUnits: update.completedUnits)
        progress.completedUnitCount = percent
        // W30 : le détail dit un pourcentage (format du système, dans la langue de l'appareil), jamais « 35 sur 100 ».
        progress.localizedAdditionalDescription = (Double(percent) / Double(HeadlessProgressMeter.displayedTotalUnits))
            .formatted(.percent.precision(.fractionLength(0)))
        progress.localizedDescription = update.stage.description
    }

    @MainActor
    private func result(
        for outcome: HeadlessQuestionOutcome
    ) async throws -> some IntentResult & ReturnsValue<TrivaAnswerEntity> & ProvidesDialog {
        switch outcome {
        case .answered(let answer):
            return .result(
                value: TrivaAnswerEntity(answer),
                dialog: IntentDialog(LocalizedStringResource(stringLiteral: Self.spokenText(for: answer)))
            )
        case .consentRequired(let providerName):
            // Ne devrait pas arriver (la politique l'a déjà vu) : même réponse que la politique.
            throw try await stopBeforeSending(for: .needsCloudConsent(providerName: providerName))
        case .failed(let message):
            throw AskTrivaError.message(message)
        case .noReliableSources:
            throw AskTrivaError.message(ChatViewModel.noReliableSourcesMessage)
        case .interrupted:
            throw AskTrivaError.message(HeadlessQuestionOutcome.interruptedMessage)
        }
    }

    /// Ce que Siri lit : la réponse, précédée d'un mot si la question a été coupée à 2 000 caractères.
    static func spokenText(for answer: HeadlessAnswer) -> String {
        answer.questionWasTruncated ? "\(HeadlessAnswer.truncationNotice) \(answer.spoken)" : answer.spoken
    }

    // MARK: - Ce qui demande d'ouvrir Triva

    /// L'erreur à lancer quand la question ne part pas. Si le système permet de passer au premier plan, Triva
    /// s'ouvre ; sinon, le message seul.
    @MainActor
    private func stopBeforeSending(for decision: HeadlessDecision) async throws -> any Error {
        switch decision {
        case .run:
            return AskTrivaError.message(HeadlessQuestionOutcome.interruptedMessage)
        case .needsEngineChoice:
            let dialog = HeadlessQuestionPolicy.engineChoiceDialog
            guard systemContext.currentMode.canContinueInForeground else { return AskTrivaError.message(dialog) }
            return needsToContinueInForegroundError(IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
        case .needsAINotice:
            let dialog = HeadlessQuestionPolicy.aiNoticeDialog
            guard systemContext.currentMode.canContinueInForeground else { return AskTrivaError.message(dialog) }
            return needsToContinueInForegroundError(IntentDialog(LocalizedStringResource(stringLiteral: dialog)))
        case .needsCloudConsent(let providerName):
            let dialog = HeadlessQuestionPolicy.consentDialog(providerName: providerName)
            if systemContext.currentMode.canContinueInForeground {
                try await continueInForeground(
                    IntentDialog(LocalizedStringResource(stringLiteral: dialog)),
                    alwaysConfirm: false
                )
                // Triva est au premier plan : la question attend dans la barre de saisie, JAMAIS envoyée.
                SystemRouteDispatcher.shared.submit(.draft(question))
            }
            return AskTrivaError.message(dialog)
        }
    }
}
