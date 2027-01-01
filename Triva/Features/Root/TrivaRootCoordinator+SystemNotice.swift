//
//  TrivaRootCoordinator+SystemNotice.swift
//  Triva
//
//  Mission X1 : les informations que le partage fait afficher sous les capsules de la fenêtre (texte coupé aux 2 000
//  premiers caractères, fichier qui n'a pas pu être copié). Une information n'ouvre rien et n'envoie rien.
//

import Foundation

/// Textes des informations du partage (validés par Ben le 2027-01-01).
nonisolated enum SystemNoticeMessages {
    static let fileNotCopied = String(
        localized: "Le fichier partagé n'a pas pu être copié dans Triva (place insuffisante ?). Partage-le de nouveau.",
        comment: "Information sous la barre de saisie : un fichier partagé depuis une autre app n'a pas pu être enregistré dans Triva. Tutoiement."
    )

    /// F3 : la boîte de partage garde 10 partages ; les plus anciens ont été retirés (validé par Ben le 2027-01-01).
    static func sharesDropped(count: Int) -> String {
        count == 1
            ? String(
                localized: "1 partage plus ancien n'a pas pu être gardé.",
                comment: "Information : la boîte de partage garde 10 partages au plus ; un seul partage plus ancien a été retiré."
            )
            : String(
                localized: "\(count) partages plus anciens n'ont pas pu être gardés.",
                comment: "Information : la boîte de partage garde 10 partages au plus ; %lld partages plus anciens (au moins 2) ont été retirés."
            )
    }
}

extension TrivaRootCoordinator {
    func applyNotice(_ notice: SystemNotice) -> SystemRouteOutcome {
        selection = .search
        session.ensureChatViewModel()
        guard let controller = session.chatViewModel?.attachmentController else { return .ignored }
        switch notice {
        case .truncatedText:
            controller.reportTruncatedText()
        case .fileNotCopied:
            controller.reportRefusal(SystemNoticeMessages.fileNotCopied)
        case .sharesDropped(let count):
            controller.reportInformation(SystemNoticeMessages.sharesDropped(count: count))
        }
        return .noticeShown
    }
}
