// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class KitchenOwnerDraftQueueTests: XCTestCase {
  func testUndoAfterOwnerRecoveryFirstDrainsTheRetainedDraftEdit() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "KitchenOwnerDraftQueue").defaults
    let firstOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-queue-tests:first")
    let secondOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-queue-tests:second")
    var observedOwner = firstOwner
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-queue-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { observedOwner }
    )
    let app = try AppRuntime.testing(.init(kitchenOwner: identity))
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    let accepted = await history.editDraft(editor.id, command: .addIngredientSection)
    XCTAssertTrue(accepted)
    let ingredientSections = editor.session.ingredientSections
    XCTAssertEqual(ingredientSections.count, 1)

    observedOwner = secondOwner
    await app.storeRefresh.revalidateOwner()
    // A gesture already dispatched to the presentation waits for its original owner.
    history.enqueueDraftEdit(editor.id, command: .addInstructionSection)
    await history.waitForDraftCommands()
    XCTAssertTrue(editor.session.instructionSections.isEmpty)

    observedOwner = firstOwner
    await app.storeRefresh.revalidateOwner()
    await history.undo()

    XCTAssertEqual(editor.session.ingredientSections, ingredientSections)
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    await history.redo()
    XCTAssertEqual(editor.session.ingredientSections, ingredientSections)
    XCTAssertEqual(editor.session.instructionSections.count, 1)
    await history.disconnect()
  }
}
