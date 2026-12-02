//
//  SearchSession+Agentic.swift
//  Triva
//
//  Created by ben podrojsky on 26/11/2026.
//

import Foundation

/// Enquêteur de la recherche web d'un envoi (tâche 2.4, spec §2.5) : construit SEULEMENT pour Apple
/// Intelligence et un mode où la règle `AgenticResearchSetting` l'allume (Fiable ; les autres modes seulement
/// avec l'argument de débogage). MLX et les clés cloud reçoivent `nil` : leur pipeline est intouché.
extension SearchSession {
    /// Appelé par `ChatViewModel` juste après `resolveProviderForSending()`, sans suspension : la route du
    /// modèle (`appleModel.lastSendingRoute`) est celle de CE même envoi.
    ///
    /// - Parameter mode: mode de réponse de cet envoi (`responseModeForSending`).
    func agenticResearcherForSending(
        mode: ResponseMode,
        defaults: UserDefaults = .standard
    ) -> (any AgenticResearching)? {
        let isEnabled = AgenticResearchSetting.isEnabled(for: mode, in: defaults)
        guard Self.usesAgenticResearch(engine: engine, isEnabled: isEnabled) else { return nil }
        let coordinator = appleModel
        return AgenticResearcherFactory.researcher(
            route: coordinator.lastSendingRoute,
            onPrivateCloudFailure: { [weak coordinator] failure in coordinator?.recordFailure(failure) }
        )
    }

    /// Mode de CE envoi, comme le lit `ChatViewModel` (`readResponseMode`) : le mode imposé à la session
    /// (Raccourcis), sinon le mode mémorisé.
    var responseModeForSending: ResponseMode {
        responseModeOverride ?? ChatViewModel.persistedResponseMode()
    }

    /// Règle pure : Apple Intelligence et règle du mode allumée (`AgenticResearchSetting`), rien d'autre.
    static func usesAgenticResearch(engine: AIEngineOption, isEnabled: Bool) -> Bool {
        isEnabled && engine == .appleIntelligence
    }
}
