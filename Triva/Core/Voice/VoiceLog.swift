//
//  VoiceLog.swift
//  Triva
//
//  Mission MV : un seul journal pour la voix (dictée et lecture), catégorie « voice », lisible dans l'app Console du Mac
//  avec l'iPhone branché. JAMAIS de texte dicté ni de texte lu : seulement des états, des codes et des réglages
//  système (catégorie audio, identifiant de voix). Tout est en `.notice` et `.public` pour être visible sans débogueur.
//

import Foundation
import os

nonisolated enum VoiceLog {
    static let category = "voice"
    static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Triva", category: category)
}
