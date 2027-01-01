//
//  HeadlessQuestionRunner.swift
//  Triva
//
//  Chantier 2.1 (mission B) : pose UNE question à Triva sans fenêtre (Siri, Raccourcis) et rend ce qui en sort.
//  Le travail est celui du `ChatViewModel` (le même pipeline que l'écran de recherche, la même conversation dans
//  l'historique) ; ce lanceur ajoute ce qu'une action sans écran exige : une question assainie, la garde du
//  consentement cloud AVANT tout envoi, la progression, l'annulation, et un résultat simple à rendre.
//

import Foundation

/// Ce que Siri et Raccourcis reçoivent d'une réponse.
nonisolated struct HeadlessAnswer: Sendable, Equatable {
    let question: String
    /// Texte complet, sans marques [n] ni mise en forme.
    let text: String
    /// Extrait lu à voix haute.
    let spoken: String
    let sourceTitles: [String]
    /// Adresses web (http, https) seulement.
    let sourceLinks: [URL]
    let conversationID: UUID?
    /// La question a été coupée aux 2 000 premiers caractères avant d'être posée : Siri le dit avant la réponse.
    var questionWasTruncated: Bool = false

    /// Texte validé par Ben le 2027-01-01.
    static let truncationNotice = String(
        localized: "Ta question a été coupée aux 2 000 premiers caractères.",
        comment: "Phrase lue par Siri avant la réponse : la question dépassait la limite et a été raccourcie. Tutoiement."
    )
}

nonisolated enum HeadlessQuestionOutcome: Sendable, Equatable {
    case answered(HeadlessAnswer)
    /// Pas d'accord pour ce fournisseur cloud : RIEN n'est parti.
    case consentRequired(providerName: String)
    case failed(message: String)
    case noReliableSources
    case interrupted

    /// Texte quand la recherche s'arrête avant sa fin sans cause plus précise (validé par Ben le 2027-01-01).
    static let interruptedMessage = String(
        localized: "La recherche a été interrompue.",
        comment: "Message d'erreur de Siri et Raccourcis : la recherche s'est arrêtée avant la fin."
    )
    /// Texte quand la question est vide ou illisible (validé par Ben le 2027-01-01).
    static let unreadableQuestionMessage = String(
        localized: "Triva n'a pas compris ta question. Réessaie.",
        comment: "Message d'erreur de Siri et Raccourcis : la question est vide ou illisible. Tutoiement."
    )
    /// Texte quand l'échec n'a laissé aucun message (validé par Ben le 2027-01-01).
    static let unknownFailureMessage = String(
        localized: "La recherche n'a pas abouti. Réessaie.",
        comment: "Message d'erreur de Siri et Raccourcis : la recherche a échoué sans cause précise. Tutoiement."
    )
}

/// Étape annoncée au système pendant la recherche.
nonisolated enum HeadlessProgressStage: Sendable, Equatable {
    case searching
    case reading(sourceCount: Int)
    case writing

    /// Étape d'après ce que la réponse en cours porte. Les sources sont connues avant le premier texte :
    /// entre les deux, « Lecture de N sources ».
    static func stage(generationStage: GenerationStage, sourceCount: Int, hasText: Bool) -> HeadlessProgressStage {
        switch generationStage {
        case .analyzing, .searching:
            return .searching
        case .writing:
            if hasText || sourceCount == 0 { return .writing }
            return .reading(sourceCount: sourceCount)
        }
    }

    var description: String {
        switch self {
        case .searching:
            String(localized: "Recherche…", comment: "Étape de progression affichée par le système pendant que Triva cherche sur le web (Siri, Raccourcis).")
        case .reading(let count):
            count == 1
                ? String(localized: "Lecture d'une source", comment: "Étape de progression : Triva lit une seule page web.")
                : String(localized: "Lecture de \(count) sources", comment: "Étape de progression : Triva lit plusieurs pages web. %lld est le nombre de sources (au moins 2).")
        case .writing:
            String(localized: "Rédaction…", comment: "Indicateur d'état affiché pendant que l'IA rédige la réponse (étape de progression).")
        }
    }

    /// Plage de la barre de progression pour cette étape : elle part de `start` et s'approche de `cap` sans
    /// jamais l'atteindre tout à fait.
    var band: (start: Int64, cap: Int64) {
        switch self {
        case .searching: (20, 300)
        case .reading: (300, 450)
        case .writing: (450, 950)
        }
    }
}

/// Ce que le lanceur annonce : l'étape et l'avancement de la barre, à CHAQUE battement.
nonisolated struct HeadlessProgressUpdate: Sendable, Equatable {
    let stage: HeadlessProgressStage
    let completedUnits: Int64
}

/// Fait avancer la barre de progression d'un cran à chaque battement, sans jamais reculer. Le système exige un
/// avancement RÉGULIER d'une action longue (sans quoi il peut l'annuler) : la rédaction d'un modèle local dure
/// 20 à 60 s sans changer d'étape, la barre doit pourtant bouger. Logique pure.
nonisolated struct HeadlessProgressMeter: Sendable, Equatable {
    static let totalUnits: Int64 = 1_000
    /// À chaque battement, la barre avance de (distance restante au plafond de l'étape) / ce diviseur, au moins 1.
    static let creepDivisor: Int64 = 100

    /// W30 : ce que le système affiche. Raccourcis montrait « 350/1000 » ; sur 100, l'avancement EST un pourcentage.
    /// Le compteur interne reste en millièmes : sur 100, la barre toucherait son plafond en quelques secondes et
    /// cesserait de bouger pendant une longue rédaction.
    static let displayedTotalUnits: Int64 = 100

    private(set) var completedUnits: Int64 = 0

    /// L'avancement en centièmes (`displayedTotalUnits`) d'un avancement en millièmes : arrondi vers le bas, donc
    /// jamais en arrière et jamais 100 avant la fin.
    static func displayedUnits(forCompletedUnits units: Int64) -> Int64 {
        let clamped = min(max(units, 0), totalUnits)
        return clamped * displayedTotalUnits / totalUnits
    }

    /// Un battement dans cette étape ; rend l'avancement.
    @discardableResult
    mutating func tick(stage: HeadlessProgressStage) -> Int64 {
        let band = stage.band
        if completedUnits < band.start {
            completedUnits = band.start
        } else if completedUnits < band.cap {
            let step = max(1, (band.cap - completedUnits) / Self.creepDivisor)
            completedUnits = min(band.cap, completedUnits + step)
        }
        return completedUnits
    }
}

@MainActor
final class HeadlessQuestionRunner {
    private let chatViewModel: ChatViewModel
    /// Garde en vie ce dont le modèle de chat dépend (la session sans fenêtre : ses closures ne la retiennent pas).
    private let owner: AnyObject?
    private let pollInterval: Duration

    init(chatViewModel: ChatViewModel, retaining owner: AnyObject? = nil, pollInterval: Duration = .milliseconds(250)) {
        self.chatViewModel = chatViewModel
        self.owner = owner
        self.pollInterval = pollInterval
    }

    /// Pose la question et attend la fin. `onProgress` reçoit l'étape et l'avancement à CHAQUE battement
    /// (`pollInterval`), jamais une étape ni un avancement en arrière.
    func run(
        question: String,
        onProgress: @escaping @MainActor (HeadlessProgressUpdate) -> Void
    ) async -> HeadlessQuestionOutcome {
        guard let sanitized = ExternalQuerySanitizer.sanitizeReportingTruncation(question) else {
            return .failed(message: HeadlessQuestionOutcome.unreadableQuestionMessage)
        }
        let cleaned = sanitized.text
        // Garde du consentement cloud : AVANT tout, rien n'est écrit ni envoyé sans l'accord.
        // Le texte de `TrivaStory` ne part à aucune IA : rien à consentir.
        if !chatViewModel.answersWithStory(cleaned), let request = chatViewModel.consentRequestBeforeSending() {
            return .consentRequired(providerName: request.titleName)
        }
        chatViewModel.startSend(query: cleaned)
        guard let sendTask = chatViewModel.sendTask else { return .interrupted }

        let ticker = Task { @MainActor in await self.reportProgress(onProgress) }
        await withTaskCancellationHandler {
            await sendTask.value
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
        ticker.cancel()
        return outcome(for: cleaned, wasTruncated: sanitized.wasTruncated)
    }

    /// Arrête la recherche en cours ; la réponse partielle est gardée dans l'historique, comme avec « Stop ».
    func cancel() {
        chatViewModel.stop()
    }

    // MARK: - Progression

    private func reportProgress(_ onProgress: @MainActor (HeadlessProgressUpdate) -> Void) async {
        var meter = HeadlessProgressMeter()
        var last: HeadlessProgressStage?
        while !Task.isCancelled {
            var stage = currentStage()
            if let last, stage.band.start < last.band.start { stage = last }
            let units = meter.tick(stage: stage)
            onProgress(HeadlessProgressUpdate(stage: stage, completedUnits: units))
            last = stage
            try? await Task.sleep(for: pollInterval)
        }
    }

    private func currentStage() -> HeadlessProgressStage {
        guard let answer = chatViewModel.messages.last, answer.role == .assistant else { return .searching }
        return HeadlessProgressStage.stage(
            generationStage: answer.generationStage,
            sourceCount: answer.sources.count,
            hasText: !answer.text.isEmpty
        )
    }

    // MARK: - Résultat

    private func outcome(for question: String, wasTruncated: Bool) -> HeadlessQuestionOutcome {
        guard let answer = chatViewModel.messages.last, answer.role == .assistant else { return .interrupted }
        switch answer.status {
        case .completed:
            return completedOutcome(for: answer, question: question, wasTruncated: wasTruncated)
        case .failed:
            if let notice = chatViewModel.offlineNotice { return .failed(message: notice.reason.message) }
            return .failed(message: chatViewModel.errorDescription ?? HeadlessQuestionOutcome.unknownFailureMessage)
        case .noReliableSources:
            return .noReliableSources
        case .interrupted, .streaming:
            return .interrupted
        }
    }

    private func completedOutcome(for answer: ChatViewModel.Message, question: String, wasTruncated: Bool) -> HeadlessQuestionOutcome {
        let visible = ChatViewModel.visibleText(of: answer.segments)
        // Le texte de Ben est rendu et lu en entier, mise en paragraphes gardée, signé.
        if TrivaStory.isAnswer(visible) {
            return .answered(HeadlessAnswer(
                question: question,
                text: TrivaStory.signedAnswer,
                spoken: TrivaStory.signedAnswer,
                sourceTitles: [],
                sourceLinks: [],
                conversationID: chatViewModel.currentConversationID,
                questionWasTruncated: wasTruncated
            ))
        }
        let text = AnswerPlainText.plain(from: visible)
        guard !text.isEmpty else {
            return .failed(message: chatViewModel.errorDescription ?? HeadlessQuestionOutcome.unknownFailureMessage)
        }
        return .answered(HeadlessAnswer(
            question: question,
            text: text,
            spoken: AnswerPlainText.spoken(from: visible),
            sourceTitles: answer.sources.map(\.title),
            sourceLinks: answer.sources.compactMap { Self.webURL($0.url) },
            conversationID: chatViewModel.currentConversationID,
            questionWasTruncated: wasTruncated
        ))
    }

    /// Une adresse web seulement : Raccourcis ne reçoit jamais `file:`, `javascript:` ni autre schéma.
    private static func webURL(_ string: String) -> URL? {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host() != nil else { return nil }
        return url
    }
}
