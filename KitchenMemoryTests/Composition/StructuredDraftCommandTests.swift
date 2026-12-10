// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class StructuredDraftCommandTests: XCTestCase {
  func testDraftWithholdsOnlySaveWhileTheUnrelatedRedoRemainsAvailable() async throws {
    let app = try AppRuntime.testing()
    let library = app.libraryModel
    library.loadIfNeeded()
    let original = try XCTUnwrap(library.recipes.first)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    let draft = try XCTUnwrap(library.drafts.begin(original))
    var changed = draft.session
    changed.title = "Revised title"
    XCTAssertTrue(draft.updateRecipeDetails(from: changed))
    let published = await history.publishDraft(draft.id, drafts: library.drafts)
    XCTAssertEqual(published?.removedDraft, true)
    let organization = try XCTUnwrap(library.organization)
    let folder = Folder.ID()
    organization.perform { try $0.prepare(folder: .create(id: folder, name: "Menu", parentID: nil)) }
    await history.move([original.id], to: folder)
    await history.undo()
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertTrue(manager.canUndo)
    XCTAssertTrue(manager.canRedo)
    let retained = try XCTUnwrap(library.drafts.begin(library.recipes.first { $0.id == original.id }))
    history.refreshAvailability()
    XCTAssertFalse(manager.canUndo)
    XCTAssertTrue(manager.canRedo)
    manager.redo()
    await history.waitForNativeOperations()
    XCTAssertEqual(organization.snapshot?.folders.primaryFolder(for: original.id), folder)
    XCTAssertTrue(library.drafts.discard(retained.id))
    await history.disconnect()
  }

  func testRapidYieldGesturesAreDeliveredInOrderBeforeUndo() async throws {
    let app = try AppRuntime.testing()
    let library = app.libraryModel
    library.loadIfNeeded()
    library.beginEditing()
    let editor = try XCTUnwrap(library.editor)
    let presentation = app.organizationHistory.presentation(for: UUID())
    await presentation.open()
    editor.perform(.setYieldScaling(true), history: presentation)
    for _ in 0..<3 {
      editor.perform(.changeYieldQuantity(.adjust(bound: .lower, by: 1)), history: presentation)
    }
    await presentation.waitForDraftCommands()
    XCTAssertEqual(editor.session.recipeYield?.quantity?.lowerBound?.numerator, 4)
    for expected in [3, 2, 1] {
      await presentation.undo()
      XCTAssertEqual(editor.session.recipeYield?.quantity?.lowerBound?.numerator, expected)
    }
    await presentation.undo()
    XCTAssertNil(editor.session.recipeYield)
    XCTAssertFalse(presentation.failed)
    await presentation.disconnect()
  }
}
