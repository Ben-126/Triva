//
//  MLXProvider+Availability.swift
//  Triva
//
//  Created by ben podrojsky on 11/11/2026.
//

import Foundation

extension MLXProvider {
    /// Le modèle `modelID` est-il ENTIÈREMENT sur le disque ? Sert au mode hors connexion (tâche 1.16) :
    /// savoir, sans réseau, si `prepare()` peut charger le modèle ou s'il lui faudrait le télécharger.
    ///
    /// Critère : au moins un fichier de poids `.safetensors` lisible dans le dossier du modèle
    /// (`modelStorageDirectory(for:)`). Le cache Hugging Face y range les poids dans `blobs/` et en
    /// expose des liens dans `snapshots/<révision>/` ; un téléchargement interrompu laisse un blob
    /// `.incomplete` SANS lien dans `snapshots/`, ou un lien cassé : `fileExists` suit le lien et
    /// répond non dans les deux cas. Un modèle découpé (`…-00001-of-00003`) n'est compté que si tous ses
    /// morceaux sont dans le même dossier. Un dossier vide ou seulement partiel n'est donc jamais compté.
    ///
    /// Écart assumé : on ne vérifie pas que TOUS les fichiers du modèle (tokenizer, config) sont là. Si
    /// l'un manque, `prepare()` échoue hors connexion et `ChatViewModel` ramène le même message
    /// (`OfflineBlockReason.localModelUnavailable`) : jamais une attente dans le vide.
    nonisolated static func hasDownloadedWeights(modelID: String, fileManager: FileManager = .default) -> Bool {
        hasDownloadedWeights(in: modelStorageDirectory(for: modelID), fileManager: fileManager)
    }

    /// Sort le dossier des modèles des sauvegardes : ils se retéléchargent et pèsent jusqu'à 19 Go.
    /// Appelée avant chaque chargement, donc aussi pour les modèles téléchargés par une version précédente.
    nonisolated static func excludeModelsFromBackup(storageDirectory: URL, fileManager: FileManager = .default) {
        let root = storageDirectory.deletingLastPathComponent()
        // Au mieux : un échec n'empêche pas de charger le modèle.
        try? fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        AppGroupFileStore.excludeFromBackup(root)
    }

    /// Logique pure du critère, testable sur un dossier temporaire.
    nonisolated static func hasDownloadedWeights(in directory: URL, fileManager: FileManager = .default) -> Bool {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return false }
        // Morceaux présents, par dossier, nom et nombre total : deux instantanés ne se complètent pas.
        var parts: [String: Set<String>] = [:]
        for case let url as URL in enumerator where url.pathExtension == "safetensors" {
            guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else { continue }
            let name = url.deletingPathExtension().lastPathComponent
            guard let match = name.wholeMatch(of: /(.+)-([0-9]+)-of-([0-9]+)/), let total = Int(match.3) else { return true }
            let key = url.deletingLastPathComponent().path(percentEncoded: false) + "|\(match.1)|\(total)"
            parts[key, default: []].insert(String(match.2))
            if parts[key]?.count == total { return true }
        }
        return false
    }
}
