// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

/// Window-specific effects around the shared app graph's navigation intentions.
@MainActor
struct LibraryCommandActions {
  enum Command: CaseIterable {
    case newRecipe, importRecipe, saveRevision, editRecipe, startCooking, recipeHistory
    case drafts, sessions, deletedItems, recovery
  }

  let library: RecipeLibraryModel
  let sessions: CookingSessionPresentationModel
  var history: OrganizationHistoryPresentation?
  var storeRefresh: AppStoreRefresh?
  var openImport: () -> Void = {}
  var focusDestination: (RecipeLibraryNavigation.Focus) -> Void = { _ in }

  func canPerform(_ command: Command) -> Bool {
    storeRefresh?.nativeOwnerIsAdmitted != false
      && library.navigation.canPerform(command, library: library, sessions: sessions)
  }

  /// Applies window focus only after the shared navigation owner accepts the intention.
  @discardableResult
  func perform(_ command: Command) -> Bool {
    guard storeRefresh?.nativeOwnerIsAdmitted != false else { return false }
    if command == .saveRevision {
      guard canPerform(command) else { return false }
      return library.requestEditorSave(history: history)
    }
    guard library.navigation.perform(command, library: library, sessions: sessions, openImport: openImport)
    else { return false }
    focusDestination(library.navigation.focus)
    return true
  }
}
