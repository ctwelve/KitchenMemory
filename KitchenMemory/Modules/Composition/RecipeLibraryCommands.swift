// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

#if os(macOS)
import Foundation
import SwiftUI

/// Menu definitions evaluated by SwiftUI with the active scene's focused values.
///
/// ``LibraryMenuBridge`` supplies the same ``LibraryCommandActions`` used by
/// toolbars. These commands submit product intentions through those actions;
/// native text Undo/Redo continues through the text control's undo manager.
struct RecipeLibraryCommands: Commands {
  static let windowID = "recipe-library"
  static let importWindowID = "recipe-import"

  let app: PreparedApp?

  @Environment(\.openWindow) private var openWindow
  @FocusedValue(\.libraryCommandActions) private var actions
  @FocusedValue(\.libraryWindowPresent) private var libraryWindowPresent
  private var ownerIsAdmitted: Bool { app?.storeRefresh.nativeOwnerIsAdmitted != false }

  var body: some Commands {
    CommandGroup(after: .windowArrangement) {
      Button(.menuWindowNewLibrary) {
        if ownerIsAdmitted { openWindow(id: Self.windowID) }
      }
      .disabled(!ownerIsAdmitted)
      .keyboardShortcut("n", modifiers: [.command, .shift])
    }
    CommandGroup(replacing: .newItem) {
      Button(.libraryActionNewRecipe) { newRecipeActions?.perform(.newRecipe) }
        .disabled(newRecipeActions?.canPerform(.newRecipe) != true)
        .keyboardShortcut("n")
      Button(.libraryActionImportRecipe) { importActions?.perform(.importRecipe) }
        .disabled(importActions?.canPerform(.importRecipe) != true)
        .keyboardShortcut("i", modifiers: [.command, .shift])
    }
    CommandGroup(replacing: .saveItem) {
      action(.recipeEditorReviseActionSave, .saveRevision).keyboardShortcut("s")
    }
    CommandGroup(after: .sidebar) {
      Divider()
      action(.recipeDraftsTitle, .drafts)
      action(.sessionHistoryTitle, .sessions)
      action(.deletedItemsTitle, .deletedItems)
      action(.recoveryTitle, .recovery)
    }
    CommandMenu(.menuRecipeTitle) {
      action(.recipeActionEdit, .editRecipe).keyboardShortcut("e", modifiers: [.command, .shift])
      action(.sessionActionStart, .startCooking).keyboardShortcut("k", modifiers: [.command, .shift])
      action(.sessionHistoryRecipeTitle, .recipeHistory)
    }
  }

  private var importActions: LibraryCommandActions? {
    Self.resolveImportActions(app: app, focused: actions, libraryWindowPresent: libraryWindowPresent == true) {
      openWindow(id: Self.importWindowID)
    }
  }

  private var newRecipeActions: LibraryCommandActions? {
    Self.resolveNewRecipeActions(app: app, focused: actions, libraryWindowPresent: libraryWindowPresent == true) {
      openWindow(id: Self.windowID)
    }
  }

  /// Uses focused window actions, or opens a library window when none is present.
  static func resolveNewRecipeActions(
    app: PreparedApp?, focused: LibraryCommandActions?, libraryWindowPresent: Bool,
    openLibrary: @escaping () -> Void
  ) -> LibraryCommandActions? {
    guard app?.storeRefresh.nativeOwnerIsAdmitted != false else { return nil }
    if libraryWindowPresent { return focused }
    return app.map {
      LibraryCommandActions(library: $0.libraryModel, sessions: $0.sessionModel, storeRefresh: $0.storeRefresh,
                            focusDestination: { _ in openLibrary() })
    }
  }

  /// Uses focused window actions, or the dedicated import window outside the library.
  static func resolveImportActions(
    app: PreparedApp?, focused: LibraryCommandActions?, libraryWindowPresent: Bool,
    openImport: @escaping () -> Void
  ) -> LibraryCommandActions? {
    guard app?.storeRefresh.nativeOwnerIsAdmitted != false else { return nil }
    // A window with blocked actions must not fall through to the app command.
    if libraryWindowPresent { return focused }
    return app.map {
      LibraryCommandActions(library: $0.libraryModel, sessions: $0.sessionModel, storeRefresh: $0.storeRefresh,
                            openImport: openImport)
    }
  }

  private func action(_ title: LocalizedStringResource, _ command: LibraryCommandActions.Command) -> some View {
    Button(title) { if ownerIsAdmitted { actions?.perform(command) } }
      .disabled(!ownerIsAdmitted || actions?.canPerform(command) != true)
  }
}
#endif
