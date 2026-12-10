// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation
import SwiftUI

/// A native binding and dialog adapter over one KitchenKit-owned draft.
///
/// ``RecipeLibraryModel`` caches this presentation by draft identity; an editor
/// view's `@Bindable` exposes writable projections of the same object. Binding
/// writes to ``session`` call the setter, which asks Kit to copy recipe details
/// while preserving ingredients and captured metadata owned by the live draft.
@MainActor
@Observable
final class RecipeEditingModel: Identifiable {
  let draft: RecipeEditingDraft
  @ObservationIgnored private(set) lazy var componentImportProposals: [RecipeComponentImportProposal] =
    draft.reconciliation == nil ? draft.session.importedComponentProposals : []
  var usesAdvancedEditor = false
  var confirmsDiscard = false
  var id: UUID { draft.id }
  var original: StoredRecipe? { draft.original }
  var concerns: [RecipeImportConcern] { draft.concerns }
  var pendingSave: RecipeSaveCommand? { draft.pendingSave }
  var isImportCandidate: Bool { draft.isImportCandidate }
  var canSaveRevision: Bool { draft.canSaveRevision }
  /// Bindings for recipe details; Kit preserves live ingredients and captured metadata.
  var session: RecipeEditSession {
    get { draft.session }
    set { draft.updateRecipeDetails(from: newValue) }
  }

  init(draft: RecipeEditingDraft) { self.draft = draft }

  func perform(_ command: RecipeDraftHistoryCommand, history: OrganizationHistoryPresentation?) {
    guard let history else { return }
    history.enqueueDraftEdit(id, command: command)
  }

  func setAdvancedEditor(_ advanced: Bool, locale: Locale) {
    draft.finishIngredientText(locale: locale)
    usesAdvancedEditor = advanced
  }

  /// Resolves each read by identity so row movement does not retarget an edit.
  ///
  /// A binding is a getter/setter pair, not a stored copy of the ingredient.
  /// Writes return through Kit's structured-ingredient operation so text and
  /// precision representations remain coordinated.
  func ingredientBinding(_ ingredient: RecipeIngredient) -> Binding<RecipeIngredient> {
    Binding(
      get: { self.session.ingredientSections.lazy.flatMap(\.ingredients)
        .first(where: { $0.id == ingredient.id }) ?? ingredient },
      set: { self.draft.updateIngredient($0) }
    )
  }

  func instructionSectionBinding(_ section: InstructionSection) -> Binding<InstructionSection> {
    Binding(
      get: { self.session.instructionSections.first(where: { $0.id == section.id }) ?? section },
      set: { value in
        guard let index = self.session.instructionSections.firstIndex(where: { $0.id == section.id }) else { return }
        self.session.instructionSections[index] = value
      }
    )
  }

  func instructionStepBinding(_ step: InstructionStep,
                              in sectionID: InstructionSection.ID) -> Binding<InstructionStep> {
    Binding(
      get: {
        self.session.instructionSections.first(where: { $0.id == sectionID })?.steps
          .first(where: { $0.id == step.id }) ?? step
      },
      set: { value in
        var updated = self.session
        guard let section = updated.instructionSections.firstIndex(where: { $0.id == sectionID }),
              let index = updated.instructionSections[section].steps.firstIndex(where: { $0.id == step.id }) else {
          return
        }
        updated.instructionSections[section].steps[index] = value
        self.session = updated
      }
    )
  }

  func equipmentBinding(_ item: EquipmentItem) -> Binding<EquipmentItem> {
    Binding(
      get: { self.session.equipment?.first(where: { $0.id == item.id }) ?? item },
      set: { value in
        guard let index = self.session.equipment?.firstIndex(where: { $0.id == item.id }) else { return }
        self.session.equipment?[index] = value
      }
    )
  }
}

extension RecipeLibraryModel {
  var authoringItems: [RecipeEditingModel] {
    let ids = Set(drafts.drafts.map(\.id))
    editingPresentations = editingPresentations.filter { ids.contains($0.key) }
    return drafts.drafts.map(presentation)
  }

  func presentation(for draft: RecipeEditingDraft) -> RecipeEditingModel {
    if let retained = editingPresentations[draft.id], retained.draft === draft { return retained }
    let model = RecipeEditingModel(draft: draft)
    editingPresentations[draft.id] = model
    return model
  }

  func beginEditing(_ original: StoredRecipe? = nil) {
    guard navigation.canLeave(), let draft = drafts.begin(original) else { return }
    navigation.move(to: .editor(draft.id))
  }

  func closeEditor() {
    navigation.move(to: .recipe)
  }

  @discardableResult
  func selectRecipeForReading(_ id: Recipe.ID?) -> Bool {
    navigation.selectRecipe(id)
  }

  @discardableResult
  func resumeEditingDraft(_ id: UUID) -> Bool {
    guard drafts.drafts.contains(where: { $0.id == id }) else { return false }
    return navigation.move(to: .editor(id))
  }

  func retryEditingStorage() { drafts.retryStorage() }

  func discardEditor(confirmed: Bool) {
    guard confirmed, let editor else { return }
    if drafts.discard(editor.id) { navigation.move(to: .recipe) }
  }

  @discardableResult
  func saveEditor() -> Bool {
    guard let editor, let publication = drafts.save(editor.id) else { return false }
    return finishPublication(publication, draftID: editor.id)
  }

  @discardableResult
  func requestEditorSave(history: OrganizationHistoryPresentation?) -> Bool {
    guard let history else { return saveEditor() }
    guard let editor, editor.canSaveRevision, !isSavingEditor else { return false }
    let draftID = editor.id
    isSavingEditor = true
    Task {
      defer { isSavingEditor = false; history.refreshAvailability() }
      if let publication = await history.publishDraft(draftID, drafts: drafts) {
        _ = finishPublication(publication, draftID: draftID)
      }
    }
    return true
  }

  private func finishPublication(_ publication: RecipeDrafts.Publication, draftID: UUID) -> Bool {
    if navigation.destination == .editor(draftID) {
      navigation.reconcileRecipeSelection(publication.recipeID)
      reload()
      if publication.removedDraft { navigation.move(to: .recipe) }
    } else {
      reload()
    }
    return publication.removedDraft
  }
}

extension RecipeLibraryModel {
  @discardableResult
  func beginReconciliation(_ comparison: RecipeReconciliation) -> Bool {
    guard navigation.canLeave() else { return false }
    do {
      let draft = try drafts.beginReconciliation(comparison)
      return navigation.move(to: .editor(draft.id))
    } catch {
      reconciliationFailureMessage = error as? RecipeReconciliationError == .existingDraft
        ? .recipeComparisonExistingDraft : .recipeComparisonStorageFailure
      reconciliationFailed = true
      return false
    }
  }
}
