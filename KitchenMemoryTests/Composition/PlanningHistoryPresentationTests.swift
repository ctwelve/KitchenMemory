// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class PlanningHistoryPresentationTests: XCTestCase {
  func testNativePlanningHistoryRefreshesOnUndoAndRedoAndRetainsItsRecipe() async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let presentation = app.organizationHistory.presentation(for: UUID())
    await presentation.open()
    presentation.updateLocale(Locale(identifier: "en-US"))
    let manager = try XCTUnwrap(presentation.nativeUndoManager)
    let id = PlannedCook.ID()
    let selection = PlannedCookSelection(recipeID: recipe.id, revisionID: recipe.revision.id)
    let accepted = await presentation.applyPlanning(.create(id, selection, nil))
    XCTAssertTrue(accepted)
    let created = presentation.planningRevision
    XCTAssertGreaterThan(created, 0)
    XCTAssertEqual(manager.undoActionName, "Plan Meal")
    manager.undo()
    await presentation.waitForNativeOperations()
    XCTAssertEqual(try app.plannedCooks.plan(id: id)?.isDeleted, true)
    XCTAssertGreaterThan(presentation.planningRevision, created)
    let undone = presentation.planningRevision
    presentation.updateLocale(Locale(identifier: "fr-CA"))
    XCTAssertEqual(manager.redoActionName, "Planifier un repas")
    manager.redo()
    await presentation.waitForNativeOperations()
    XCTAssertEqual(try app.plannedCooks.plan(id: id)?.isDeleted, false)
    XCTAssertGreaterThan(presentation.planningRevision, undone)
    XCTAssertTrue(app.libraryModel.recipes.contains { $0.id == recipe.id })
    await presentation.disconnect()
  }
}
