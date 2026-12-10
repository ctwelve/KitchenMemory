// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import Observation
import UndoKit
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

  func testOwnerRejectionDuringHistoryOpeningRetainsTheQueuedDraftEdit() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "KitchenOwnerDraftQueueOpening").defaults
    let owner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-queue-tests:first")
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-queue-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { owner }
    )
    let app = try AppRuntime.testing(.init(kitchenOwner: identity))
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let conflicting = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "second-owner"), name: kitchen.name)
    let organization = try XCTUnwrap(app.libraryModel.organization)
    let sessions = HistorySessions()
    let history = OrganizationHistoryPresentation(
      history: RecipeOrganizationHistory(repository: SwiftDataRecipeOrganizationRepository(
        modelContainer: app.modelContainer), sessions: sessions, drafts: app.libraryModel.drafts),
      organization: organization,
      scope: RecipeOrganizationHistoryScope(ownerID: owner, storeID: "queue-opening-test",
        kitchenID: kitchen.id, logicalSceneID: UUID()),
      historyURL: directory.appending(path: "History.sqlite", directoryHint: .notDirectory)
    )
    history.storeRefresh = app.storeRefresh
    var rejectedDuringOpen = false
    sessions.entriesDidChange = {
      guard !rejectedDuringOpen, sessions.entries.first?.status.phase == .opening else { return }
      rejectedDuringOpen = true
      do {
        try app.recipeRepository.save(conflicting)
        XCTAssertFalse(app.storeRefresh.perform())
      } catch { XCTFail("Could not introduce the owner conflict: \(error)") }
    }
    defer { sessions.entriesDidChange = nil }

    history.enqueueDraftEdit(editor.id, command: .addInstructionSection)
    await history.waitForDraftCommands()
    XCTAssertTrue(rejectedDuringOpen)
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertTrue(editor.session.instructionSections.isEmpty)

    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    await history.waitForDraftCommands()

    let sections = editor.session.instructionSections
    XCTAssertEqual(sections.count, 1)
    await history.undo()
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    await history.redo()
    XCTAssertEqual(editor.session.instructionSections, sections)
    await history.disconnect()
  }

  func testSuccessfulHistoryRetryResumesTheQueuedDraftEdit() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let historyDirectory = directory.appending(path: "Scene", directoryHint: .isDirectory)
    try Data([0]).write(to: historyDirectory)
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let history = OrganizationHistoryPresentation(
      history: RecipeOrganizationHistory(repository: SwiftDataRecipeOrganizationRepository(
        modelContainer: app.modelContainer), drafts: app.libraryModel.drafts),
      organization: try XCTUnwrap(app.libraryModel.organization),
      scope: RecipeOrganizationHistoryScope(ownerID: app.ownerID, storeID: "retry-open-test",
        kitchenID: kitchen.id, logicalSceneID: UUID()),
      historyURL: historyDirectory.appending(path: "History.sqlite", directoryHint: .notDirectory)
    )
    history.enqueueDraftEdit(editor.id, command: .addInstructionSection)
    await history.waitForDraftCommands()
    XCTAssertTrue(history.failed)
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    try FileManager.default.removeItem(at: historyDirectory)

    let applied = expectation(description: "Retry resumes the retained draft edit")
    withObservationTracking {
      _ = editor.session.instructionSections
    } onChange: { applied.fulfill() }
    await history.retry()
    await fulfillment(of: [applied], timeout: 2)

    XCTAssertEqual(editor.session.instructionSections.count, 1)
    await history.disconnect()
  }

  func testOwnerRejectionDuringHistoryRetryRestoresNativeUndoAfterRecovery() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let historyDirectory = directory.appending(path: "Scene", directoryHint: .isDirectory)
    try Data([0]).write(to: historyDirectory)
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let conflicting = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "second-owner"), name: kitchen.name)
    let sessions = HistorySessions()
    let history = OrganizationHistoryPresentation(
      history: RecipeOrganizationHistory(repository: SwiftDataRecipeOrganizationRepository(
        modelContainer: app.modelContainer), sessions: sessions, drafts: app.libraryModel.drafts),
      organization: try XCTUnwrap(app.libraryModel.organization),
      scope: RecipeOrganizationHistoryScope(ownerID: app.ownerID, storeID: "retry-owner-test",
        kitchenID: kitchen.id, logicalSceneID: UUID()),
      historyURL: historyDirectory.appending(path: "History.sqlite", directoryHint: .notDirectory)
    )
    history.storeRefresh = app.storeRefresh
    await history.open()
    XCTAssertTrue(history.failed)
    XCTAssertNil(history.attachedManager)
    try FileManager.default.removeItem(at: historyDirectory)

    var rejectedDuringOpen = false
    sessions.entriesDidChange = {
      guard !rejectedDuringOpen, sessions.entries.first?.status.phase == .opening else { return }
      rejectedDuringOpen = true
      do {
        try app.recipeRepository.save(conflicting)
        XCTAssertFalse(app.storeRefresh.perform())
      } catch { XCTFail("Could not introduce the owner conflict: \(error)") }
    }
    defer { sessions.entriesDidChange = nil }
    await history.retry()
    XCTAssertTrue(rejectedDuringOpen)
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertNil(history.attachedManager)

    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    await history.open()
    let accepted = await history.editDraft(editor.id, command: .addInstructionSection)
    XCTAssertTrue(accepted)
    XCTAssertEqual(editor.session.instructionSections.count, 1)
    XCTAssertNotNil(history.attachedManager)
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertTrue(manager.canUndo)
    manager.undo()
    await history.waitForNativeOperations()
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    await history.disconnect()
  }

  func testReadyEngineStillNeedsNativeAttachmentAfterInterruptedOpen() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let scope = RecipeOrganizationHistoryScope(ownerID: app.ownerID, storeID: "reattach-test",
      kitchenID: kitchen.id, logicalSceneID: UUID())
    let url = directory.appending(path: "History.sqlite", directoryHint: .notDirectory)
    let engine = RecipeOrganizationHistory(repository: SwiftDataRecipeOrganizationRepository(
      modelContainer: app.modelContainer), drafts: app.libraryModel.drafts)
    let history = OrganizationHistoryPresentation(history: engine,
      organization: try XCTUnwrap(app.libraryModel.organization), scope: scope, historyURL: url)

    // Model the interrupted-open boundary once the real engine has opened, before native attachment.
    try await engine.open(scope: scope, historyURL: url)
    XCTAssertEqual(engine.session?.status.phase, .ready)
    XCTAssertNil(history.attachedManager)
    history.refresh()
    XCTAssertFalse(history.ready)

    await history.open()
    XCTAssertTrue(history.ready)
    let accepted = await history.editDraft(editor.id, command: .addInstructionSection)
    XCTAssertTrue(accepted)
    XCTAssertEqual(editor.session.instructionSections.count, 1)
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertTrue(manager.canUndo)
    manager.undo()
    await history.waitForNativeOperations()
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    await history.disconnect()
  }

  func testOwnerRecoveryQueuesBehindTheEarlierUnsettledEdit() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "KitchenOwnerBusyDraftQueue").defaults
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

    let started = expectation(description: "The earlier edit owns the history presentation")
    var releaseEarlierEdit: CheckedContinuation<Void, Never>?
    defer { releaseEarlierEdit?.resume() }
    let earlier = Task { @MainActor in
      await history.submitHistoryChange {
        await withCheckedContinuation { continuation in
          releaseEarlierEdit = continuation
          started.fulfill()
        }
        return try await history.history.editDraft(editor.id, command: .addIngredientSection)
      }
    }
    await fulfillment(of: [started], timeout: 2)
    XCTAssertTrue(history.busy)

    observedOwner = secondOwner
    await app.storeRefresh.revalidateOwner()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    history.enqueueDraftEdit(editor.id, command: .addInstructionSection)
    observedOwner = firstOwner
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    await history.waitForDraftCommands()
    XCTAssertTrue(history.busy)
    XCTAssertTrue(editor.session.instructionSections.isEmpty)

    let release = try XCTUnwrap(releaseEarlierEdit)
    releaseEarlierEdit = nil
    release.resume()
    let accepted = await earlier.value
    XCTAssertTrue(accepted)
    if editor.session.instructionSections.isEmpty {
      let applied = expectation(description: "The retained edit applies after the earlier edit settles")
      withObservationTracking {
        _ = editor.session.instructionSections
      } onChange: { applied.fulfill() }
      await fulfillment(of: [applied], timeout: 2)
    }

    let ingredients = editor.session.ingredientSections
    let instructions = editor.session.instructionSections
    XCTAssertEqual(ingredients.count, 1)
    XCTAssertEqual(instructions.count, 1)
    await history.undo()
    XCTAssertEqual(editor.session.ingredientSections, ingredients)
    XCTAssertTrue(editor.session.instructionSections.isEmpty)
    await history.redo()
    XCTAssertEqual(editor.session.instructionSections, instructions)
    await history.disconnect()
  }
}
