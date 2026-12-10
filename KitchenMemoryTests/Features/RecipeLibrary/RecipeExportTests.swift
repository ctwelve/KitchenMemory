// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class RecipeExportTests: XCTestCase {
  func testExportUsesOnlyTheAdmittedCurrentSelectionAndLeavesDraftsUntouched() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let model = app.libraryModel
    model.loadIfNeeded()
    let recipe = try model.library.create(from: RecipeDraft(title: "Crème brûlée"))
    let other = try model.library.create(from: RecipeDraft(title: "Unrelated"))
    model.reload()
    model.selectedRecipeID = recipe.id
    let before = model.drafts.drafts.map(\.id)
    let archive = try await model.exportRecipe(recipe)
    XCTAssertEqual(archive.prefix(4), Data([0x50, 0x4b, 3, 4]))
    model.selectedRecipeID = other.id
    do {
      _ = try await model.exportRecipe(recipe)
      XCTFail("A stale toolbar action must not export another selection.")
    } catch CocoaError.fileReadNoPermission {}
    var checks = 0
    let ownerMatches = model.exportOwnerMatches
    model.exportOwnerMatches = {
      checks += 1
      return checks == 1
    }
    do {
      _ = try await model.exportRecipe(other)
      XCTFail("An ownership change while encoding must discard the result.")
    } catch CocoaError.fileReadNoPermission {}
    XCTAssertEqual(checks, 2)
    model.exportOwnerMatches = ownerMatches
    model.authoringOwnerEpoch = { nil }
    do {
      _ = try await model.exportRecipe(other)
      XCTFail("A locked owner must not release a Recipe.")
    } catch CocoaError.fileReadNoPermission {}
    XCTAssertEqual(model.drafts.drafts.map(\.id), before)
    XCTAssertEqual(try model.library.load().recipes.count, 2)
  }
}
