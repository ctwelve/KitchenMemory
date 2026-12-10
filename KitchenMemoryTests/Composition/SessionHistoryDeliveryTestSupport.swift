// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

@MainActor
final class InterruptedProgressHistoryRepository: SessionHistoryRepository {
  let base: SwiftDataRecipeOrganizationRepository
  var rejectNextAcceptance = false
  var failNextAcceptance = false
  init(_ base: SwiftDataRecipeOrganizationRepository) { self.base = base }
  func historySessionIDs(in scope: RecipeOrganizationHistoryScope, generation: UUID) throws -> Set<CookingSession.ID> {
    try base.historySessionIDs(in: scope, generation: generation)
  }
  func prepareHistoryProgress(_ sessionID: CookingSession.ID, to progress: SessionProgress,
                              in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryProgress(sessionID, to: progress, in: scope)
  }
  func prepareHistoryScale(_ sessionID: CookingSession.ID, to scale: SessionWorkingScale,
                           in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryScale(sessionID, to: scale, in: scope)
  }
  func prepareHistoryOutcome(_ sessionID: CookingSession.ID, to outcome: SessionOutcome?,
                             in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryOutcome(sessionID, to: outcome, in: scope)
  }
  func prepareHistoryDisposition(
    _ sessionID: CookingSession.ID, deleting: Bool, intentionID: UUID,
    observedDeletionIDs: [SessionDeletion.ID], in scope: RecipeOrganizationHistoryScope
  ) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryDisposition(sessionID, deleting: deleting, intentionID: intentionID,
      observedDeletionIDs: observedDeletionIDs, in: scope)
  }
  func historyHasAdoptedDisposition(
    _ receipt: RecipeOrganizationHistoryReceipt, generation: UUID, in scope: RecipeOrganizationHistoryScope
  ) throws -> Bool {
    try base.historyHasAdoptedDisposition(receipt, generation: generation, in: scope)
  }
  func prepareHistoryEntry(
    _ sessionID: CookingSession.ID, operation: SessionEntryHistoryOperation, in scope: RecipeOrganizationHistoryScope
  ) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryEntry(sessionID, operation: operation, in: scope)
  }
  func load(in kitchenID: Kitchen.ID) throws -> RecipeOrganization { try base.load(in: kitchenID) }
  func accept(_ command: RecipeOrganizationCommand, firstSave: RecipeSaveCommand?) throws {
    try base.accept(command, firstSave: firstSave)
  }
  func prepareHistoryMove(_ recipeID: Recipe.ID, to folderID: Folder.ID?, in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryChange? { try base.prepareHistoryMove(recipeID, to: folderID, in: scope) }
  func prepareHistoryMove(_ recipeIDs: Set<Recipe.ID>, to folderID: Folder.ID?,
                          in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryChange? { try base.prepareHistoryMove(recipeIDs, to: folderID, in: scope) }
  func prepareHistoryTags(_ recipeIDs: Set<Recipe.ID>, tagID: Tag.ID, adding: Bool,
                          in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryTags(recipeIDs, tagID: tagID, adding: adding, in: scope)
  }
  func prepareHistoryDelivery(_ change: RecipeOrganizationHistoryChange, memberID: UUID, token: UndoKit.HistoryToken,
                              in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryDelivery {
    try base.prepareHistoryDelivery(change, memberID: memberID, token: token, in: scope)
  }
  func prepareHistoryDelete(_ command: RecipeDeleteCommand, in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryDelete(command, in: scope)
  }
  func prepareHistoryRestore(_ command: RecipeRestoreCommand, in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryRestore(command, in: scope)
  }
  func prepareHistorySave(_ command: RecipeSaveCommand, in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryChange {
    try base.prepareHistorySave(command, in: scope)
  }
  func historySaveWasAccepted(_ command: RecipeSaveCommand, in scope: RecipeOrganizationHistoryScope) throws -> Bool {
    try base.historySaveWasAccepted(command, in: scope)
  }
  func acceptHistory(_ delivery: RecipeOrganizationHistoryDelivery) throws -> RecipeOrganizationHistoryReceipt {
    try acceptHistory(delivery, save: nil)
  }
  func acceptHistory(_ delivery: RecipeOrganizationHistoryDelivery, save: RecipeSaveCommand?)
    throws -> RecipeOrganizationHistoryReceipt {
    if failNextAcceptance { failNextAcceptance = false; throw LostReply() }
    if rejectNextAcceptance {
      rejectNextAcceptance = false
      throw RecipeOrganizationHistoryError.ineligible
    }
    return try base.acceptHistory(delivery, save: save)
  }
  func recoverHistory(_ delivery: RecipeOrganizationHistoryDelivery) throws -> RecipeOrganizationHistoryReceipt {
    return try base.recoverHistory(delivery)
  }
  func historyReceipt(for token: UndoKit.HistoryToken, in scope: RecipeOrganizationHistoryScope)
    throws -> RecipeOrganizationHistoryReceipt? {
    try base.historyReceipt(for: token, in: scope)
  }
  func historyIsEligible(in scope: RecipeOrganizationHistoryScope, generation: UUID) throws -> Bool {
    return try base.historyIsEligible(in: scope, generation: generation)
  }
  private struct LostReply: Error {}
}

extension InterruptedProgressHistoryRepository: SessionPhotoHistoryRepository {
  func prepareHistoryPhoto(_ sessionID: CookingSession.ID, operation: SessionPhotoHistoryOperation,
                           in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryPhoto(sessionID, operation: operation, in: scope)
  }

  func acceptPhotoHistory(_ delivery: RecipeOrganizationHistoryDelivery, inputs: [SessionPhotoInput])
    throws -> RecipeOrganizationHistoryReceipt {
    try base.acceptPhotoHistory(delivery, inputs: inputs)
  }
}
