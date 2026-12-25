//
//  ScalarCap.swift
//  Triva
//
//  Une limite en « caractères » ne borne pas les octets : un `Character` Swift porte un nombre illimité de marques
//  combinantes (1 800 000 octets pour UN caractère). Ce plafond en scalaires s'ajoute aux limites en caractères.
//

nonisolated extension String {
    /// Scalaires par caractère demandé : large pour tout texte réel (emoji et écritures composées compris en moyenne).
    static let scalarsPerCharacterCap = 4
    /// Plancher : une très petite limite ne doit pas couper un emoji composé (7 scalaires ou plus).
    static let minimumScalarCap = 64

    static func scalarCap(forCharacters maxCharacters: Int) -> Int {
        maxCharacters > Int.max / scalarsPerCharacterCap
            ? Int.max
            : Swift.max(minimumScalarCap, maxCharacters * scalarsPerCharacterCap)
    }

    /// Au plus `scalarCap(forCharacters:)` scalaires. Coupe sur un scalaire, au besoin au milieu d'un « caractère » :
    /// seul un texte anormal atteint ce plafond, et le rendre vide cacherait tout.
    func cappedToScalars(forCharacters maxCharacters: Int) -> (text: String, wasCapped: Bool) {
        let scalars = unicodeScalars
        guard let end = scalars.index(scalars.startIndex, offsetBy: Self.scalarCap(forCharacters: maxCharacters), limitedBy: scalars.endIndex),
              end < scalars.endIndex else {
            return (self, false)
        }
        return (String(scalars[..<end]), true)
    }
}
