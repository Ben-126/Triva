//
//  ByteCountText.swift
//  Triva
//
//  Created by ben podrojsky on 12/11/2026.
//

import Foundation

/// Taille de fichier écrite dans la langue de l'app (« 430 Mo », « 1,05 Go » en français ; « 430 MB »,
/// « 1.05 GB » en anglais) pour tous les écrans de modèles.
///
/// POURQUOI une `locale` explicite : `ByteCountFormatter` suit la langue de l'APP, pas celle de la phrase autour.
/// Tant que le projet se déclarait en anglais, il écrivait « 430 MB » et « 1,05 GB » (virgule française, unités
/// anglaises) à côté de « ~4,5 Go à télécharger » écrit à la main dans le catalogue (finding Q3 n°41). Maintenant
/// que l'interface est traduite, la langue du formateur est celle de l'interface (`.autoupdatingCurrent`), la
/// même que celle des phrases autour. Les tests passent leur propre `locale` pour ne dépendre de rien.
nonisolated enum ByteCountText {
    static func string(forByteCount bytes: Int64, locale: Locale = .autoupdatingCurrent) -> String {
        bytes.formatted(.byteCount(style: .file).locale(locale))
    }

    /// Variante pour les tailles non signées lues sur disque ou dans le catalogue.
    static func string(forByteCount bytes: UInt64, locale: Locale = .autoupdatingCurrent) -> String {
        string(forByteCount: Int64(clamping: bytes), locale: locale)
    }
}
