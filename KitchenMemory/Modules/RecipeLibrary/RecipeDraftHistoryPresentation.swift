// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

func draftHistoryActionName(_ payload: HistoryPayload, locale: Locale) -> String? {
  guard payload.family == RecipeDraftHistoryPresentation.family,
        let name = try? JSONDecoder().decode(RecipeDraftHistoryPresentation.self, from: payload.data) else {
    return nil
  }
  return draftHistoryNames[name.action]?.localized(for: locale)
}

private let draftHistoryNames: [RecipeDraftHistoryAction: LocalizedStringResource] = [
  .removeIngredient: .recipeDraftHistoryRemoveIngredient,
  .addIngredient: .recipeDraftHistoryAddIngredient,
  .moveIngredient: .recipeDraftHistoryMoveIngredient,
  .addIngredientSection: .recipeDraftHistoryAddIngredientSection,
  .removeIngredientSection: .recipeDraftHistoryRemoveIngredientSection,
  .moveIngredientSection: .recipeDraftHistoryMoveIngredientSection,
  .acceptInterpretation: .recipeDraftHistoryAcceptInterpretation,
  .keepDetails: .recipeDraftHistoryKeepDetails,
  .ingredientPresentation: .recipeDraftHistoryIngredientPresentation,
  .ingredientOptional: .recipeDraftHistoryIngredientOptional,
  .ingredientScaling: .recipeDraftHistoryIngredientScaling,
  .ingredientQuantity: .recipeDraftHistoryIngredientQuantity,
  .packageQuantity: .recipeDraftHistoryPackageQuantity,
  .addPackage: .recipeDraftHistoryAddPackage,
  .removePackage: .recipeDraftHistoryRemovePackage,
  .addInstructionSection: .recipeDraftHistoryAddInstructionSection,
  .removeInstructionSection: .recipeDraftHistoryRemoveInstructionSection,
  .moveInstructionSection: .recipeDraftHistoryMoveInstructionSection,
  .addInstructionStep: .recipeDraftHistoryAddInstructionStep,
  .removeInstructionStep: .recipeDraftHistoryRemoveInstructionStep,
  .moveInstructionStep: .recipeDraftHistoryMoveInstructionStep,
  .alternatives: .recipeAlternativesEdit,
  .instructionTemperature: .recipeDraftHistoryInstructionTemperature,
  .addEquipment: .recipeDraftHistoryAddEquipment,
  .removeEquipment: .recipeDraftHistoryRemoveEquipment,
  .moveEquipment: .recipeDraftHistoryMoveEquipment,
  .equipmentOptional: .recipeDraftHistoryEquipmentOptional,
  .equipmentQuantity: .recipeDraftHistoryEquipmentQuantity,
  .yieldScaling: .recipeDraftHistoryYieldScaling,
  .yieldQuantity: .recipeDraftHistoryYieldQuantity,
  .reaffirmClaim: .recipeClaimsReaffirm,
  .correctClaim: .recipeClaimsCorrect,
  .removeClaim: .recipeClaimsRemove,
  .addComponent: .recipeComponentAdd,
  .editComponent: .recipeComponentEdit,
  .removeComponent: .recipeComponentRemove,
  .addHeroPhoto: .recipeDraftHistoryAddHeroPhoto,
  .replaceHeroPhoto: .recipeDraftHistoryReplaceHeroPhoto,
  .removeHeroPhoto: .recipeDraftHistoryRemoveHeroPhoto,
  .addGalleryPhotos: .recipeDraftHistoryAddGalleryPhotos,
  .removeGalleryPhoto: .recipeDraftHistoryRemoveGalleryPhoto,
  .moveGalleryPhoto: .recipeDraftHistoryMoveGalleryPhoto,
]

extension OrganizationHistoryPresentation {
  func editDraftPhoto(_ draftID: UUID, command: RecipeDraftPhotoCommand) async -> RecipeDraftPhotoResult {
    do {
      return try await submitDraftPhoto { try await history.editDraftPhoto(draftID, command: command) }
    } catch {
      return .retentionFailed
    }
  }

  func incorporateSessionPhoto(
    _ id: SessionPhoto.ID, from closureID: SessionClosure.ID, in draftID: UUID, using sessions: CookingSessions
  ) async throws -> RecipeDraftPhotoResult {
    try await submitDraftPhoto {
      try await history.incorporateSessionPhoto(id, from: closureID, in: draftID, using: sessions)
    }
  }

  private func submitDraftPhoto(_ submit: @MainActor () async throws -> RecipeDraftPhotoResult)
    async throws -> RecipeDraftPhotoResult {
    guard await openForOwnerWork() else { return .retentionFailed }
    guard available, ready, !busy else { return .retentionFailed }
    busy = true
    defer { busy = false; refresh() }
    return try await submit()
  }

  func confirmDraftPhoto(_ fallback: RecipeDraftPhotoFallback) -> Bool {
    guard nativeOwnerIsAdmitted, available, ready, !busy else { return false }
    let accepted = history.confirmDraftPhoto(fallback)
    if accepted { refresh() }
    return accepted
  }
}
