//
//  XMLAttributeGuard.swift
//  Triva
//
//  Contrôle d'un XML non fiable (.docx, flux, arXiv) AVANT `XMLParser`, qui traite une balise ouvrante entière d'un bloc, en
//  temps quadratique sur ses attributs et ses `xmlns` (320 000 attributs : 32 s), sans délai ni annulation possibles.
//  Une limite en octets se contournerait (un « > » est permis dans une valeur) et refuserait de vrais gros attributs :
//  on compte donc les « = » hors guillemets de chaque balise.
//
//  Ce qui cacherait des « = » à ce compte est refusé : déclarations de DTD (mesuré : une entité peut contenir une balise
//  entière, développée par l'analyseur) et encodages non compatibles avec l'ASCII (mesuré : UTF-7, UTF-32,
//  EBCDIC et ISO-2022-JP sont acceptés par l'analyseur).
//

import Foundation

nonisolated struct XMLAttributeGuard: Sendable {
    private enum State {
        case text
        case lessThan
        /// Après « <! » : commentaire, CDATA ou DOCTYPE, rien d'autre.
        case exclamation([UInt16])
        /// Commentaire ou CDATA : fini par deux `marker` puis « > ».
        case skipped(marker: Unicode.Scalar, seen: Int)
        /// « <? … ?> » ; `content` n'est gardé que tant que ce peut être la déclaration XML.
        case instruction(content: [UInt16]?, afterQuestionMark: Bool)
        case tag(equals: Int)
        case quoted(Unicode.Scalar, equals: Int)
    }

    private enum Width { case unknown, single, littleEndian, bigEndian }

    /// Une vraie déclaration tient en moins de 100 caractères.
    private static let maxDeclarationLength = 256
    private static let namespacePrefix = Array("xmlns".unicodeScalars)
    private static let comment = Array("--".utf16)
    private static let cdata = Array("[CDATA[".utf16)
    private static let doctype = Array("DOCTYPE".utf16)

    private let maxAttributesPerTag: Int
    /// Sur tout le document : empilées sur des balises imbriquées, les déclarations d'espaces de noms s'ajoutent et
    /// chaque élément suivant les parcourt (mesuré : 4 Mo de flux, plus de 10 s).
    private let maxNamespaceDeclarations: Int
    private var namespaceDeclarations = 0
    /// Lettres de « xmlns » déjà vues dans la balise en cours.
    private var namespaceLetters = 0
    private var state = State.text
    private var width = Width.unknown
    /// Premier octet, ou octet orphelin d'une paire UTF-16 à cheval sur deux blocs.
    private var pending: UInt8?

    /// Flux Découvrir et réponse arXiv : une vraie balise a une dizaine d'attributs. Plus bas que pour un .docx, faute de
    /// délai de lecture : des milliers de balises juste sous la limite s'additionnent sur 4 Mo. Certains Atom redéclarent
    /// un espace de noms par article.
    static let feed = XMLAttributeGuard(maxAttributesPerTag: 1_000, maxNamespaceDeclarations: 2_000)

    init(maxAttributesPerTag: Int, maxNamespaceDeclarations: Int) {
        self.maxAttributesPerTag = maxAttributesPerTag
        self.maxNamespaceDeclarations = maxNamespaceDeclarations
    }

    mutating func accepts(_ data: Data) -> Bool {
        data.withUnsafeBytes { accepts($0.bindMemory(to: UInt8.self)) }
    }

    /// Bloc suivant du document ; `false` = à refuser. L'état est gardé d'un bloc à l'autre.
    mutating func accepts(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        var index = 0
        if width == .unknown {
            guard detectWidth(bytes, &index) else { return false }
        }
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if width == .single {
                guard consume(UInt16(byte)) else { return false }
            } else if let first = pending {
                pending = nil
                let unit = width == .littleEndian ? UInt16(byte) << 8 | UInt16(first) : UInt16(first) << 8 | UInt16(byte)
                guard consume(unit) else { return false }
            } else {
                pending = byte
            }
        }
        return true
    }

    /// D'après les deux premiers octets, comme l'analyseur. Refusés : EBCDIC (« <? » = 4C 6F) et UTF-32 gros-boutiste
    /// (« < » = 00 00 00 3C, lu par l'analyseur sans déclaration) ; il refuse lui-même les autres UTF-32.
    private mutating func detectWidth(_ bytes: UnsafeBufferPointer<UInt8>, _ index: inout Int) -> Bool {
        guard !bytes.isEmpty else { return true }
        let first: UInt8
        if let kept = pending {
            first = kept
        } else {
            first = bytes[index]
            index += 1
        }
        guard index < bytes.count else {
            pending = first
            return true
        }
        let second = bytes[index]
        pending = nil
        switch (first, second) {
        case (0x4C, 0x6F), (0, 0): return false
        case (0xFF, 0xFE): width = .littleEndian
        case (0xFE, 0xFF): width = .bigEndian
        case (_, 0): width = .littleEndian
        case (0, _): width = .bigEndian
        default:
            width = .single
            return consume(UInt16(first))
        }
        // UTF-16 : la marque d'ordre est sautée, sinon la première paire est du texte.
        if first >= 0xFE {
            index += 1
        } else {
            pending = first
        }
        return true
    }

    private mutating func consume(_ unit: UInt16) -> Bool {
        // Une moitié de paire UTF-16 n'est aucun des signes cherchés.
        let scalar: Unicode.Scalar = Unicode.Scalar(unit) ?? " "
        switch state {
        case .text:
            if scalar == "<" { state = .lessThan }
        case .lessThan:
            switch scalar {
            case "!": state = .exclamation([])
            case "?": state = .instruction(content: [], afterQuestionMark: false)
            default:
                state = .tag(equals: 0)
                return consume(unit)
            }
        case .exclamation(var name):
            name.append(unit)
            if name == Self.comment {
                state = .skipped(marker: "-", seen: 0)
            } else if name == Self.cdata {
                state = .skipped(marker: "]", seen: 0)
            } else if name == Self.doctype {
                state = .tag(equals: 0)
            } else if Self.comment.starts(with: name) || Self.cdata.starts(with: name) || Self.doctype.starts(with: name) {
                state = .exclamation(name)
            } else {
                // <!ENTITY, <!ATTLIST… : jamais dans un vrai flux ni un vrai .docx.
                return false
            }
        case let .skipped(marker, seen):
            if scalar == ">", seen >= 2 {
                state = .text
            } else {
                state = .skipped(marker: marker, seen: scalar == marker ? seen + 1 : 0)
            }
        case let .instruction(content, afterQuestionMark):
            return consumeInstruction(unit, content: content, afterQuestionMark: afterQuestionMark)
        case let .tag(equals):
            guard countNamespaceDeclaration(scalar) else { return false }
            switch scalar {
            case "=":
                guard equals < maxAttributesPerTag else { return false }
                state = .tag(equals: equals + 1)
            case "\"", "'": state = .quoted(scalar, equals: equals)
            case ">": state = .text
            case "<": state = .lessThan
            default: break
            }
        case let .quoted(quote, equals):
            if scalar == quote { state = .tag(equals: equals) }
        }
        return true
    }

    private mutating func countNamespaceDeclaration(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == Self.namespacePrefix[namespaceLetters] {
            namespaceLetters += 1
        } else {
            namespaceLetters = scalar == Self.namespacePrefix[0] ? 1 : 0
        }
        guard namespaceLetters == Self.namespacePrefix.count else { return true }
        namespaceLetters = 0
        namespaceDeclarations += 1
        return namespaceDeclarations <= maxNamespaceDeclarations
    }

    private mutating func consumeInstruction(_ unit: UInt16, content: [UInt16]?, afterQuestionMark: Bool) -> Bool {
        if afterQuestionMark, unit == 0x3E {
            state = .text
            return content.map(allowsDeclaredEncoding) ?? true
        }
        var kept = content
        kept?.append(unit)
        if let current = kept, current.count == 4, !Self.startsXMLDeclaration(current) { kept = nil }
        if let current = kept, current.count > Self.maxDeclarationLength { return false }
        state = .instruction(content: kept, afterQuestionMark: unit == 0x3F)
        return true
    }

    private static func startsXMLDeclaration(_ content: [UInt16]) -> Bool {
        content.starts(with: "xml".utf16) && content.count > 3 && [0x20, 0x09, 0x0A, 0x0D].contains(content[3])
    }

    /// Compatibles ASCII seulement, et UTF-16 si et seulement si les octets le sont.
    private func allowsDeclaredEncoding(_ content: [UInt16]) -> Bool {
        guard Self.startsXMLDeclaration(content) else { return true }
        let declaration = String(decoding: content, as: UTF16.self)
        return declaration.components(separatedBy: "encoding").dropFirst().allSatisfy { rest in
            let value = rest.drop { $0.isWhitespace || $0 == "=" }
            guard let quote = value.first, quote == "\"" || quote == "'" else { return false }
            let name = value.dropFirst().prefix { $0 != quote }.lowercased()
            if width != .single { return name.hasPrefix("utf-16") }
            return ["utf-8", "utf8", "us-ascii", "ascii", "latin1"].contains(name)
                || ["iso-8859-", "windows-125", "cp125"].contains { name.hasPrefix($0) }
        }
    }
}
