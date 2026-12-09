// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenMemory
import KitchenKit
import XCTest

@MainActor
final class RecipeDispositionPresentationTests: XCTestCase {
  func testDeleteAndRestoreRouteThroughDeletedItemsWithoutDiscardingDraft() throws {
    let app = try AppRuntime.testing()
    let model = app.libraryModel
    model.loadIfNeeded()
    let original = try XCTUnwrap(model.recipes.first)
    model.beginEditing(original)
    let editor = try XCTUnwrap(model.editor)
    editor.session.title = "Local soup"
    model.closeEditor()
    model.deleteRecipe(model.library.prepareDeletion(of: original.id))
    XCTAssertNil(model.pendingDisposition)
    XCTAssertEqual(model.navigation.destination, .deletedItems)
    XCTAssertFalse(model.recipes.contains { $0.id == original.id })
    XCTAssertTrue(model.editingDrafts.contains { $0.id == editor.id })
    let deleted = try XCTUnwrap(model.deletedRecipes.first { $0.id == original.id })
    model.restoreRecipe(try model.library.prepareRestoration(of: deleted))
    XCTAssertNil(model.pendingDisposition)
    XCTAssertTrue(model.deletedRecipes.isEmpty)
    XCTAssertTrue(model.recipes.contains { $0.id == original.id })
    model.beginEditing(original)
    XCTAssertEqual(model.editor?.session.title, "Local soup")
  }

  func testCompensationRefreshKeepsTheRecipeDestinationAndFocus() throws {
    let app = try AppRuntime.testing()
    let model = app.libraryModel
    model.loadIfNeeded()
    let displayed = try XCTUnwrap(model.recipes.first)
    XCTAssertTrue(model.selectRecipeForReading(displayed.id))
    model.navigation.recipeListAnchor = displayed.id
    let focus = model.navigation.focus

    try model.library.delete(model.library.prepareDeletion(of: displayed.id))
    model.reloadAfterRecipeCompensation()
    XCTAssertEqual(model.navigation.destination, .recipe)
    XCTAssertEqual(model.selectedRecipeID, displayed.id)
    XCTAssertEqual(model.navigation.recipeListAnchor, displayed.id)
    XCTAssertEqual(model.navigation.focus, focus)
    XCTAssertNil(model.selectedRecipe)
    model.reloadAfterExternalStoreChange()
    XCTAssertEqual(model.selectedRecipeID, displayed.id)

    let deleted = try XCTUnwrap(model.deletedRecipes.first { $0.id == displayed.id })
    try model.library.restore(model.library.prepareRestoration(of: deleted))
    model.reloadAfterRecipeCompensation()
    XCTAssertEqual(model.navigation.destination, .recipe)
    XCTAssertEqual(model.selectedRecipe?.id, displayed.id)
    XCTAssertEqual(model.navigation.focus, focus)
  }

  func testFailedDispositionKeepsRetryIdentityAcrossRefresh() throws {
    let app = try AppRuntime.testing()
    let model = app.libraryModel
    model.loadIfNeeded()
    let command = model.library.prepareDeletion(of: Recipe.ID())
    model.deleteRecipe(command)
    XCTAssertEqual(model.issue, .disposition)
    model.reloadAfterExternalStoreChange()
    XCTAssertEqual(model.issue, .disposition)
    model.retryCurrentIssue()
    guard case let .delete(pending) = model.pendingDisposition else {
      XCTFail("Failed command must remain available for retry")
      return
    }
    XCTAssertEqual(pending, command)
  }
}
