import SwiftUI

/// Clés de licence portées par `SearXNGSearchResult.licenseKey`.
nonisolated enum SourcesLicense {
    static let marginaliaKey = "marginalia"
}

/// Logique pure de `SourcesListView`, testée dans
/// `MessageBubblePresentationTests.swift`.
nonisolated enum SourcesListPresentation {
    /// Symbole d'une source tirée d'un fichier joint (1.11).
    static let attachmentSymbolName = "doc.text"

    /// Source tirée d'un fichier joint plutôt que du web : reconnue à son URL
    /// synthétique `triva-attachment:<UUID>`
    /// (`UploadsSearchResultBuilder.attachmentID(fromSourceURL:)`), sans
    /// dépendre de `attachmentSourceCount` ni de l'ordre des sources.
    static func isAttachment(_ source: SearXNGSearchResult) -> Bool {
        UploadsSearchResultBuilder.attachmentID(fromSourceURL: source.url) != nil
    }

    /// « rapport.pdf, fichier joint » : VoiceOver doit savoir qu'aucun lien
    /// ne s'ouvre ici, et que la source est un document de l'utilisateur.
    static func attachmentAccessibilityLabel(title: String) -> String {
        String(localized: "\(FileAttachmentPresentation.displayName(for: title)), fichier joint", comment: "Libellé VoiceOver d'une source tirée d'un fichier joint ; %@ = nom du fichier (par exemple « rapport.pdf, fichier joint »).")
    }

    /// Mention d'une source affichée mais jamais lue (mission C1, rapport E2).
    static let unreadLabel = String(localized: "non lue", comment: "Mention (minuscules) ajoutée à une source citée dans la liste mais que l'IA n'a pas pu lire ; apparaît après le domaine (« lemonde.fr · non lue ») et dans le libellé VoiceOver.")

    /// Mention sous le domaine d'une source dont la lecture automatique a été refusée par le site,
    /// puis de son sort après un clic sur « Lire cette page » (texte validé, voir `ReadPagePresentation`).
    static func readStatusLabel(for state: SiteReadRefusals.State?) -> String? {
        switch state {
        case nil: nil
        case .refused: ReadPagePresentation.refusedLabel
        case .reading: ReadPagePresentation.readingLabel
        case .read: ReadPagePresentation.readLabel
        case .readFailed: ReadPagePresentation.failedLabel
        }
    }

    /// Le bouton « Lire cette page » n'est proposé que tant que la page n'est ni lue ni en cours de lecture.
    static func offersReadButton(for state: SiteReadRefusals.State?) -> Bool {
        state == .refused || state == .readFailed
    }

    /// Mention de licence d'une source dont le contenu est sous licence libre (mission C4, M7).
    /// arXiv : provenance seule. Wikipédia : CC BY-SA 4.0 ; Marginalia : CC BY-NC-SA 4.0 (usage non commercial, app gratuite).
    /// `nil` pour toute autre source. Textes de `textes/ecrans.md` G.2 et G.3 (validé par Ben le 2026-11-18, texte légal).
    static func licenseAttribution(for source: SearXNGSearchResult) -> LicenseAttribution? {
        let host = URL(string: source.url)?.host?.lowercased() ?? ""
        if host == "wikipedia.org" || host.hasSuffix(".wikipedia.org") {
            return LicenseAttribution(
                text: String(localized: "Wikipédia · CC BY-SA 4.0", comment: "LÉGAL — Mention de licence sous une source Wikipédia (CC BY-SA 4.0), texte validé par Ben le 2026-11-18 ; ne pas modifier le nom de la licence."), licenseName: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!
            )
        }
        if host == "arxiv.org" || host.hasSuffix(".arxiv.org") {
            // Simple provenance : pas de logo, aucune formule d'aval (arXiv API Terms of Use).
            return LicenseAttribution(text: String(localized: "Source : arXiv.org", comment: "LÉGAL — Mention de provenance sous une source arXiv (conditions d'utilisation de l'API arXiv) ; ne pas traduire « arXiv.org »."), licenseName: "", licenseURL: nil)
        }
        if source.licenseKey == SourcesLicense.marginaliaKey {
            return LicenseAttribution(
                text: String(localized: "Résultat Marginalia Search · CC BY-NC-SA 4.0", comment: "LÉGAL — Mention de licence sous une source du moteur Marginalia Search (CC BY-NC-SA 4.0), texte validé par Ben le 2026-11-18 ; ne pas modifier le nom de la licence ni « Marginalia Search »."), licenseName: "CC BY-NC-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-nc-sa/4.0/")!
            )
        }
        return nil
    }

    struct LicenseAttribution: Equatable {
        let text: String
        let licenseName: String
        /// `nil` : simple mention de provenance, sans lien.
        let licenseURL: URL?
    }

    /// Ce qui s'affiche sous le titre d'une source web : le domaine seul, sans `www.`
    /// (« lemonde.fr »), comme Découvrir. Avant la mission C1, l'URL brute et percent-encodée
    /// (« …culmine-d%C3%A9sormais-%C3%A0-330-m… ») courait sur trois lignes, et sur douze à AX3
    /// (QA Q3, finding 6). Même règle que la fiche d'une citation
    /// (`CitationPresentation.displayHost`). `nil` pour une URL sans hôte lisible.
    static func displayDomain(for source: SearXNGSearchResult) -> String? {
        CitationPresentation.displayHost(for: source)
    }

    /// Adresse qu'un toucher sur la source ouvre : une page web (http ou https) seulement. Une instance
    /// de recherche publique, qu'on ne maîtrise pas, peut renvoyer `facetime://`, `tel://` ou
    /// `shortcuts://` : un lien vers une autre app n'a rien à faire dans une liste de sources (revue
    /// R3-3). Plus strict que `CitationPresentation.isAllowedExternalLink`, qui admet aussi `mailto`.
    /// `nil` : la ligne s'affiche en texte, sans lien.
    static func openableURL(for source: SearXNGSearchResult) -> URL? {
        guard let url = URL(string: source.url),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    /// Libellé VoiceOver d'une source web : son numéro (celui des citations), son titre, son
    /// domaine, et « non lue » le cas échéant.
    static func webAccessibilityLabel(
        number: Int, title: String, domain: String, isUnread: Bool, readStatus: String? = nil
    ) -> String {
        guard let status = readStatus ?? (isUnread ? unreadLabel : nil) else {
            return String(localized: "Source \(number), \(title), \(domain)", comment: "Libellé VoiceOver d'une source web de la liste ; %lld = numéro de la source (celui des citations [1], [2]…), puis titre de la page, puis domaine du site.")
        }
        return String(localized: "Source \(number), \(title), \(domain), \(status)", comment: "Libellé VoiceOver d'une source web de la liste, avec une mention d'état à la fin ; %lld = numéro de la source, puis titre, domaine du site, et état (par exemple « non lue » ou « lecture refusée »).")
    }
}

/// Liste simple des sources d'un message assistant : titre + lien
/// uniquement, aucun scoring visuel, aucune favicon ni image — même esprit
/// que la boucle `ForEach(result.sources)` qui existait dans `resultSection`
/// de `SearchTestSection` (ancien `ContentView.swift`, test 0.7) avant d'être
/// remplacée par le vrai chat (0.8).
///
/// Chaque source web est un vrai `Link` tapable (ouvre l'URL dans le
/// navigateur par défaut) ET un seul élément d'accessibilité combiné portant
/// le trait `.isLink` — sans ça, VoiceOver traiterait titre et URL comme deux
/// `Text` quelconques (ni annoncés comme lien, ni regroupés en un seul swipe)
/// et épellerait l'URL brute lettre par lettre au lieu d'un nom d'hôte court
/// (voir `sourceRow(_:)` : le libellé d'accessibilité utilise `url.host`, pas
/// la chaîne brute).
///
/// Une source tirée d'un fichier joint (1.11) n'a pas d'adresse à ouvrir :
/// une icône de document et son nom, sans lien ni seconde ligne. Avant,
/// sa seconde ligne affichait l'URL synthétique interne
/// (`triva-attachment:<UUID>`), un identifiant sans aucun sens pour
/// l'utilisateur.
struct SourcesListView: View {
    let sources: [SearXNGSearchResult]
    /// Numéros (1-based) des sources jamais lues (`Message.uncitableSourceNumbers`) : marquées
    /// sobrement « non lue », sans être retirées (elles gardent leur rang, donc leur numéro).
    var unreadNumbers: Set<Int> = []
    /// Sources refusées à la lecture automatique par leur site (mission C4) : état partagé, observable.
    private let refusals = SiteReadRefusals.shared
    /// Dans le chat : lire la page refait aussi la réponse (mission C5). `nil` : lecture seule.
    @Environment(\.readPageAction) private var readPageAction

    var body: some View {
        // 12 entre deux sources, 4 entre titre et domaine : avant, le même écart séparait
        // titre/URL et URL/titre suivant, on ne voyait pas ce qui allait ensemble (finding 6).
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(sources.enumerated()), id: \.offset) { offset, source in
                sourceRow(source, number: offset + 1)
                    // « Coup d'œil » (chantier 2.2, M5) : la copie d'une pièce jointe, ou la page dans le navigateur intégré.
                    .sourcePreviewAction(for: source)
            }
        }
    }

    @ViewBuilder
    private func sourceRow(_ source: SearXNGSearchResult, number: Int) -> some View {
        if SourcesListPresentation.isAttachment(source) {
            attachmentRow(source, number: number)
        } else {
            webRow(source, number: number)
        }
    }

    /// Numéro de la source, au style des pastilles de citation (`CitationPresentation.badgeFont`,
    /// accent) : `[2]` dans le texte se relie d'un coup d'œil à la deuxième source (finding 9).
    /// Largeur fixe pour aligner les titres ; masqué pour VoiceOver, qui le lit dans le libellé.
    private func numberLabel(_ number: Int) -> some View {
        Text(verbatim: "\(number)")
            .font(CitationPresentation.badgeFont)
            .monospacedDigit()
            .foregroundStyle(.tint)
            .frame(minWidth: 16, alignment: .leading)
            .accessibilityHidden(true)
    }

    private func attachmentRow(_ source: SearXNGSearchResult, number: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            numberLabel(number)
            Label(FileAttachmentPresentation.displayName(for: source.title), systemImage: SourcesListPresentation.attachmentSymbolName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Source \(number), \(SourcesListPresentation.attachmentAccessibilityLabel(title: source.title))", comment: "Libellé VoiceOver d'une source tirée d'un fichier joint ; %lld = numéro de la source, puis le libellé du fichier (par exemple « rapport.pdf, fichier joint »)."))
    }

    @ViewBuilder
    private func webRow(_ source: SearXNGSearchResult, number: Int) -> some View {
        let domain = SourcesListPresentation.displayDomain(for: source)
        let isUnread = unreadNumbers.contains(number)
        let readState = refusals.state(for: source.url)
        let readStatus = SourcesListPresentation.readStatusLabel(for: readState)
        let content = HStack(alignment: .firstTextBaseline, spacing: 8) {
            numberLabel(number)
            VStack(alignment: .leading, spacing: 4) {
                Text(source.title)
                    .font(.footnote.weight(.medium))
                    // `Link` teinte son contenu avec l'accent par défaut : `.primary` explicite
                    // garde le titre neutre (finding 5/6).
                    .foregroundStyle(.primary)
                // Une seule ligne, coupée au milieu si besoin : un domaine reste reconnaissable
                // par son début et sa fin, et n'est jamais césuré.
                Text(domainLine(domain: domain ?? source.url, isUnread: isUnread, readStatus: readStatus))
                    .font(.caption)
                    // Même encre que les légendes de la réponse : en `.secondary`, le domaine
                    // mesurait 2,86:1 sur le verre en clair (décision de Ben, 4,5:1 visés).
                    .foregroundStyle(MessageBubbleView.legendStyle)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }

        VStack(alignment: .leading, spacing: 2) {
            if let url = SourcesListPresentation.openableURL(for: source), let domain {
                // `.plain` et `.leading`, constatés indispensables à l'écran (QA Q1, iOS 27) : le style
                // automatique d'un `Link` pose l'accent comme couleur de premier plan, et `.primary` /
                // `.secondary`, hiérarchiques, en héritent ; il centre aussi tout texte sur plusieurs lignes.
                Link(destination: url) { content }
                    .buttonStyle(.plain)
                    .multilineTextAlignment(.leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(SourcesListPresentation.webAccessibilityLabel(
                        number: number, title: source.title, domain: domain, isUnread: isUnread,
                        readStatus: readStatus
                    ))
                    .accessibilityAddTraits(.isLink)
                    .accessibilityIdentifier("source.link")
                    // Glisser vers Safari, Notes, le bureau (Mac, iPad) : l'adresse de la source (mission G2).
                    .sourceDraggable(SourceDragPayload.url(for: source))
            } else {
                // URL sans hôte lisible ou hors http(s) : du texte plutôt qu'un lien mort ou une autre app.
                content
            }
            if SourcesListPresentation.offersReadButton(for: readState) {
                readButton(for: source)
            }
            if let license = SourcesListPresentation.licenseAttribution(for: source) {
                licenseLine(license)
            }
        }
    }

    /// « Lire cette page » : lecture demandée par l'utilisateur, comme dans un navigateur. Aligné sous
    /// le titre (largeur du numéro + espace). Texte d'accent sobre, pas de verre : la liste est déjà
    /// posée sur la bulle (DESIGN.md : pas de verre sur verre).
    private func readButton(for source: SearXNGSearchResult) -> some View {
        Button {
            Task {
                if let readPageAction {
                    await readPageAction.perform(source.url)
                } else {
                    await refusals.readPage(url: source.url)
                }
            }
        } label: {
            Text(ReadPagePresentation.buttonTitle)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.tint)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(readPageAction?.isEnabled == false)
        .padding(.leading, 24)
        .accessibilityLabel(ReadPagePresentation.buttonAccessibilityLabel(title: source.title))
        .accessibilityIdentifier("source.readPage")
    }

    /// Mention de licence : voir `SourceLicenseLine`, partagée avec la fiche d'une citation.
    private func licenseLine(_ license: SourcesListPresentation.LicenseAttribution) -> some View {
        SourceLicenseLine(license: license)
            .padding(.leading, 24)
    }

    /// « lemonde.fr » ou « lemonde.fr · non lue » : la mention reste sur la ligne du domaine,
    /// discrète, sans couleur ni icône.
    private func domainLine(domain: String, isUnread: Bool, readStatus: String?) -> String {
        guard let status = readStatus ?? (isUnread ? SourcesListPresentation.unreadLabel : nil) else { return domain }
        return String(localized: "\(domain) · \(status)", comment: "Ligne sous le titre d'une source : le domaine du site, un point médian, puis une mention d'état (par exemple « lemonde.fr · non lue »).")
    }
}

private extension SearXNGSearchResult {
    init(previewTitle: String, previewURL: String) {
        self.init(
            title: previewTitle,
            url: previewURL,
            content: nil,
            imgSrc: nil,
            thumbnailSrc: nil,
            thumbnail: nil,
            author: nil,
            iframeSrc: nil
        )
    }
}

#Preview("Sources — clair") {
    SourcesListView(sources: [
        SearXNGSearchResult(previewTitle: "Documentation Swift Concurrency", previewURL: "https://developer.apple.com/documentation/swift/concurrency"),
        SearXNGSearchResult(previewTitle: "SearXNG — moteur de recherche", previewURL: "https://docs.searxng.org"),
    ])
    .padding(20)
}

#Preview("Sources — sombre") {
    SourcesListView(sources: [
        SearXNGSearchResult(previewTitle: "Documentation Swift Concurrency", previewURL: "https://developer.apple.com/documentation/swift/concurrency"),
        SearXNGSearchResult(previewTitle: "SearXNG — moteur de recherche", previewURL: "https://docs.searxng.org"),
    ])
    .padding(20)
    .preferredColorScheme(.dark)
}

#Preview("Sources — une non lue, AX3") {
    SourcesListView(
        sources: [
            SearXNGSearchResult(previewTitle: "La tour Eiffel culmine désormais à 330 mètres", previewURL: "https://www.lemonde.fr/culture/article/2026/03/15/la-tour-eiffel-culmine-d%C3%A9sormais-%C3%A0-330-m%C3%A8tres"),
            SearXNGSearchResult(previewTitle: "SearXNG — moteur de recherche", previewURL: "https://docs.searxng.org"),
        ],
        unreadNumbers: [2]
    )
    .padding(20)
    .dynamicTypeSize(.accessibility3)
}

#Preview("Sources — fichier joint puis web") {
    SourcesListView(sources: [
        SearXNGSearchResult(
            previewTitle: "rapport-annuel-2026.pdf",
            previewURL: UploadsSearchResultBuilder.sourceURL(for: UUID())
        ),
        SearXNGSearchResult(previewTitle: "SearXNG — moteur de recherche", previewURL: "https://docs.searxng.org"),
    ])
    .padding(20)
}


/// Mention de licence d'une source : une ligne `.caption`, même encre que le domaine ; le nom de
/// licence est cliquable (texte Markdown, rendu par `Text`). Une seule vue pour la liste des
/// sources et la fiche d'une citation (`CitationSourceCard`), donc un seul texte (mission C5).
struct SourceLicenseLine: View {
    let license: SourcesListPresentation.LicenseAttribution

    var body: some View {
        Text(attributedText)
            .font(.caption)
            .foregroundStyle(MessageBubbleView.legendStyle)
            .tint(.accentColor)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var attributedText: AttributedString {
        var text = AttributedString(license.text)
        if let url = license.licenseURL, let range = text.range(of: license.licenseName) { text[range].link = url }
        return text
    }
}
