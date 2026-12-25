//
//  SearchSession+Title.swift
//  Triva
//
//  Created by ben podrojsky on 09/12/2026.
//

import Foundation

extension SearchSession {
    /// Écrivain de titres de cette session (mission T1). Ordre : Apple Intelligence (routage existant),
    /// puis le moteur choisi, le cloud seulement avec l'accord déjà donné.
    func makeTitleWriter() -> ConversationTitleWriter {
        ConversationTitleWriter(
            appleProvider: { [weak self] in await self?.appleProviderForTitle() },
            chosenProvider: { [weak self] in await self?.chosenProviderForTitle() }
        )
    }

    /// Apple Intelligence si disponible, quel que soit le moteur choisi, par le même routage
    /// (cloud privé ou appareil) que les réponses. `nil` : indisponible.
    func appleProviderForTitle() -> (any AIGenerating)? {
        let local = AppleIntelligenceProvider()
        guard local.availabilityError == nil else { return nil }
        return appleModel.providerForSideRequest(local: local, isOffline: connectivity.isOffline)
    }

    /// Le moteur choisi par l'utilisateur (MLX seulement s'il est déjà chargé), quand Apple Intelligence n'est pas disponible. Jamais de
    /// feuille d'accord : sans accord cloud déjà donné pour ce fournisseur, `nil` (aucun appel).
    func chosenProviderForTitle() async -> (any AIGenerating)? {
        switch engine {
        case .appleIntelligence:
            return nil
        case .mlxLocal:
            // Jamais de chargement ni de téléchargement pour un titre : seulement un modèle déjà en mémoire.
            let pool = stores.mlxProviderPool
            guard let modelID = stores.mlxSelection.selectedModelID,
                  let model = pool.residentModel(for: modelID) else { return nil }
            return pool.generator(for: model, requester: mlxRequesterID)
        case .cloudBYOK:
            guard let selection = stores.cloudSelection.selection,
                  stores.cloudConsent.isGranted(providerID: selection.providerID) else { return nil }
            return try? await resolveProviderForSending()
        }
    }
}
