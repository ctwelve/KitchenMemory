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
    await open()
    guard available, ready, !busy else { return .retentionFailed }
    busy = true
    defer { busy = false; refresh() }
    do {
      return try await history.editDraftPhoto(draftID, command: command)
    } catch {
      return .retentionFailed
    }
  }

  func confirmDraftPhoto(_ fallback: RecipeDraftPhotoFallback) -> Bool {
    guard available, ready, !busy else { return false }
    let accepted = history.confirmDraftPhoto(fallback)
    if accepted { refresh() }
    return accepted
  }
}
