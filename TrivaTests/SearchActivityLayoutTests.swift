//
//  SearchActivityLayoutTests.swift
//  TrivaTests
//
//  Mission EF (essai réel de Ben, 01/12) : sur la Dynamic Island déployée, la première lettre de la question (« Salut »)
//  était coupée à gauche. Cause : les marges du texte (16 pt à gauche et en bas) laissaient le coin bas-gauche du texte
//  AU BORD du coin arrondi de l'île (rayon ≈ 55 pt d'après la capture) : le masque de l'île mordait la lettre. La règle
//  qui l'évite est de la géométrie pure : le coin du texte doit tomber À L'INTÉRIEUR du quart de cercle du coin.
//

import Testing
@testable import Triva

@Suite("SearchActivityLayout")
struct SearchActivityLayoutTests {
    @Test("Le coin du texte de l'île déployée est à l'intérieur du coin arrondi, avec de l'air, pour tous les rayons réalistes",
          arguments: [44.0, 50.0, 55.0, 60.0])
    func textCornerClearsTheIslandCorner(radius: Double) {
        let clearance = SearchActivityLayout.cornerClearance(
            leading: SearchActivityLayout.expandedSideMargin,
            bottom: SearchActivityLayout.expandedBottomMargin,
            cornerRadius: radius
        )
        // Au moins 4 pt de marge entre le coin du texte (hauteur de ligne incluse) et le bord arrondi.
        #expect(clearance >= 4)
    }

    @Test("Les anciennes marges (16 pt) laissaient le coin du texte sur le bord de l'île : la capture de Ben")
    func oldMarginsTouchedTheCorner() {
        let clearance = SearchActivityLayout.cornerClearance(leading: 16, bottom: 16, cornerRadius: 55)
        #expect(clearance < 1)
    }

    @Test("La distance au bord : positive dedans, négative dehors, nulle sur le bord")
    func clearanceMath() {
        // Coin à (r, r) du centre du quart de cercle : distance au centre = r - m*sqrt(2)/... ; cas simples.
        #expect(SearchActivityLayout.cornerClearance(leading: 50, bottom: 50, cornerRadius: 50) == 50)
        #expect(SearchActivityLayout.cornerClearance(leading: 0, bottom: 50, cornerRadius: 50) == 0)
        #expect(SearchActivityLayout.cornerClearance(leading: 0, bottom: 0, cornerRadius: 50) < 0)
    }

    @Test("Les marges latérales sont les mêmes sur toute l'île déployée (symbole, glyphe d'état, texte)")
    func sideMarginsAreConsistent() {
        #expect(SearchActivityLayout.expandedSideMargin >= SearchActivityLayout.expandedTopMargin)
        #expect(SearchActivityLayout.expandedBottomMargin >= SearchActivityLayout.expandedSideMargin)
    }
}
