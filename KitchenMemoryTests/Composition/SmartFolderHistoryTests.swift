// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

@testable import KitchenMemory
import KitchenKit
import XCTest

@MainActor
final class SmartFolderHistoryTests: XCTestCase {
  func testExplorationStaysInItsWindowUntilAnExplicitUpdate() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let definition = try SmartFolderDefinition(name: "Saved Search", query: SmartFolderQuery(locale: .current))
    _ = try app.smartFolders.service.perform(.create(.init(), definition))
    app.smartFolders.refresh()
    let saved = try XCTUnwrap(app.smartFolders.folders.first)
    let first = SmartFolderWindow()
    let second = SmartFolderWindow()
    first.select(saved)
    second.select(saved)
    var search = definition.query
    search.text = "soup"
    first.explore(saved, query: search)
    XCTAssertEqual(first.working?.text, "soup")
    XCTAssertNil(second.working)
    XCTAssertEqual(try app.smartFolders.service.load().first?.definition, definition)
    first.leave()
    XCTAssertNil(first.id)
    XCTAssertEqual(second.id, saved.id)
  }

  func testCreateRenameDeleteUndoAndRedoKeepRecipeAuthorityUntouched() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: RecipeDraft(title: "Soup"))
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    let id = SmartFolder.ID()
    let definition = try SmartFolderDefinition(name: "Dinner", query: SmartFolderQuery(locale: .current))
    let created = await history.applySmartFolder(.create(id, definition))
    XCTAssertTrue(created)
    let original = try XCTUnwrap(app.smartFolders.service.load().first)
    let renamed = await history.applySmartFolder(try .rename(original, to: "Soup ideas"))
    XCTAssertTrue(renamed)
    let saved = try XCTUnwrap(app.smartFolders.service.load().first)
    let deleted = await history.applySmartFolder(.delete(saved))
    XCTAssertTrue(deleted)
    XCTAssertTrue(try app.smartFolders.service.load().isEmpty)
    _ = await history.history.undo()
    XCTAssertEqual(try app.smartFolders.service.load().first?.definition?.name, "Soup ideas")
    _ = await history.history.undo()
    XCTAssertEqual(try app.smartFolders.service.load().first?.definition?.name, "Dinner")
    _ = await history.history.undo()
    XCTAssertTrue(try app.smartFolders.service.load().isEmpty)
    _ = await history.history.redo()
    XCTAssertEqual(try app.smartFolders.service.load().first?.id, id)
    XCTAssertEqual(try app.libraryModel.library.load().recipes.map(\.id), [recipe.id])
  }
}
