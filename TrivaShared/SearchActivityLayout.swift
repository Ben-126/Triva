//
//  SearchActivityLayout.swift
//  TrivaShared
//
//  Mission EF (essai réel de Ben, 01/12) : sur la Dynamic Island déployée, la première lettre de la question était
//  coupée à gauche. Les marges de contenu de l'île (`contentMargins`, doc WidgetKit : « Avoid placing content too close
//  to the edges of the Dynamic Island ») étaient de 16 pt à gauche et en bas : le coin bas-gauche du texte tombait SUR
//  le bord du coin arrondi de l'île (rayon ≈ 55 pt, mesuré sur la capture), dont le masque mordait la lettre.
//
//  Ce fichier garde les marges et la règle de géométrie qui les justifie, pour les TESTER (l'extension Widgets ne l'est
//  pas) : le coin du texte doit tomber à l'intérieur du quart de cercle du coin, avec de l'air.
//

import Foundation

nonisolated enum SearchActivityLayout {
    /// Marge à gauche et à droite de tout le contenu de l'île déployée (symbole, glyphe d'état, texte).
    static let expandedSideMargin: Double = 24
    /// Marge du haut : la rangée du symbole est à côté de la caméra, loin du coin.
    static let expandedTopMargin: Double = 16
    /// Marge du bas : le texte est sur la dernière ligne, contre le coin arrondi.
    static let expandedBottomMargin: Double = 24

    /// Distance (en points) entre le coin du contenu et le bord arrondi d'un coin de rayon `cornerRadius`, quand le
    /// contenu est à `leading` du bord gauche et `bottom` du bord bas. Positive : le coin est à l'intérieur ; négative :
    /// il est coupé. Le centre du quart de cercle est à (`cornerRadius`, `cornerRadius`) du coin de l'île.
    static func cornerClearance(leading: Double, bottom: Double, cornerRadius: Double) -> Double {
        let dx = cornerRadius - leading
        let dy = cornerRadius - bottom
        // Dans la zone du coin seulement : au-delà du centre, rien ne coupe (distance au bord = distance au côté).
        guard dx > 0, dy > 0 else { return min(leading, bottom) }
        return cornerRadius - (dx * dx + dy * dy).squareRoot()
    }
}
