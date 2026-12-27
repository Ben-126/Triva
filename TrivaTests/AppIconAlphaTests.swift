//
//  AppIconAlphaTests.swift
//  TrivaTests
//
//  L'App Store refuse une icône de 1024 px qui contient un canal alpha, même entièrement opaque
//  (erreur ITMS-90717). Ce test lit les PNG du dépôt (chemin déduit de `#filePath`) pour repérer un
//  nouvel export fautif avant l'envoi à Apple.
//

import Foundation
import ImageIO
import Testing

@Suite("Icône de l'app : règles de l'App Store")
struct AppIconAlphaTests {

    private static let appStoreIconSide = 1024
    private static let iconSet = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Triva/Assets.xcassets/AppIconLegacy.appiconset")

    private struct IconSetContents: Decodable {
        struct Image: Decodable {
            let filename: String?
        }
        let images: [Image]
    }

    @Test("Chaque PNG déclaré fait 1024 × 1024 px, sans canal alpha")
    func declaredIconsHaveNoAlphaChannel() throws {
        let json = try Data(contentsOf: Self.iconSet.appending(path: "Contents.json"))
        let filenames = try JSONDecoder().decode(IconSetContents.self, from: json).images.compactMap(\.filename)
        #expect(!filenames.isEmpty, "Aucune icône déclarée dans Contents.json")

        for filename in filenames {
            let url = Self.iconSet.appending(path: filename)
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil), "Icône illisible : \(filename)")
            let properties = try #require(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                "Icône illisible : \(filename)"
            )
            #expect(properties[kCGImagePropertyPixelWidth] as? Int == Self.appStoreIconSide, "Largeur : \(filename)")
            #expect(properties[kCGImagePropertyPixelHeight] as? Int == Self.appStoreIconSide, "Hauteur : \(filename)")
            #expect(properties[kCGImagePropertyHasAlpha] as? Bool != true, "Canal alpha à retirer : \(filename)")
        }
    }
}
