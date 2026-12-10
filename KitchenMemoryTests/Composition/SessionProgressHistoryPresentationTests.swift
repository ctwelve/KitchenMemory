// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import Observation
import XCTest

@MainActor
final class SessionProgressHistoryPresentationTests: XCTestCase {
  func testUnopenedScenePendingHistoryBlocksOrdinaryDeliveryAfterRegistryRecreation() async throws {
    try await verifyDisposedRecovery(rejectedInverse: false)
  }

  func testDisposedRejectedInverseOffersExplicitDiscardWithoutChangingFacts() async throws {
    try await verifyDisposedRecovery(rejectedInverse: true)
  }

  func testActiveSceneRecoveryImmediatelyRestoresNativeUndo() async throws {
    try await verifyDisposedRecovery(rejectedInverse: false, disposed: false)
  }

  func testFrozenHistorySettlesBeforeAQueuedCommandForTheSameSession() async throws {
    try await verifyDisposedRecovery(rejectedInverse: false, queuedOutcome: true)
  }

  private func verifyDisposedRecovery(rejectedInverse: Bool, disposed: Bool = true,
                                      queuedOutcome: Bool = false) async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let organization = try XCTUnwrap(app.libraryModel.organization)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathComponent(String(repeating: "a", count: 64))
    defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
    let boundary = InterruptedProgressHistoryRepository(
      CoreDataRecipeOrganizationRepository(modelContainer: app.modelContainer))
    let registry = try OrganizationHistoryRegistry(repository: boundary, organization: organization,
      ownerID: app.ownerID, storeID: "test", kitchenID: recipe.recipe.kitchenID, directory: directory)
    registry.installSessions(app.sessionModel, repository: app.cookingSessionRepository)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let instruction = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first)
    let sceneID = UUID()
    let history = registry.presentation(for: sceneID)
    await history.open()
    boundary.failNextAcceptance = !rejectedInverse
    XCTAssertTrue(model.setInstruction(instruction.id, to: .completed, history: history))
    await model.delivery.waitForHistoryDelivery()
    if rejectedInverse {
      boundary.rejectNextAcceptance = true
      await history.undo()
      _ = try app.cookingSessions.perform(.setOutcome(
        .init(id: .init(), sessionID: session.id, authoredAt: Date()), .coarse(.okay)))
    }
    await history.disconnect()
    if disposed { history.disposeScene() }

    let restored = try OrganizationHistoryRegistry(repository: boundary, organization: organization,
      ownerID: app.ownerID, storeID: "test", kitchenID: recipe.recipe.kitchenID, directory: directory)
    let store = VolatileCookingSessionPresentationStore()
    if queuedOutcome {
      store.deliveryState = .init(pendingCommands: [
        .setOutcome(factID: .init(), sessionID: session.id, authoredAt: Date(), outcome: .coarse(.okay)),
      ])
    }
    let relaunched = CookingSessionPresentationModel(sessions: app.cookingSessions, store: store)
    restored.installSessions(relaunched, repository: app.cookingSessionRepository)
    XCTAssertTrue(relaunched.hasPendingDeliveryWork)
    XCTAssertFalse(relaunched.start(from: recipe), "No scene has opened, but its durable pending barrier still applies")
    let destination = relaunched.navigation.destination
    let resumed = restored.presentation(for: sceneID)
    await restored.recoverRetainedSessionHistory()
    if rejectedInverse {
      XCTAssertTrue(relaunched.delivery.canDiscardRetainedHistory)
      XCTAssertTrue(relaunched.hasPendingDeliveryWork)
      await restored.recoverRetainedSessionHistory(discardRejected: true)
    }
    XCTAssertEqual(relaunched.navigation.destination, destination)
    await assertRecoveredAvailability(resumed, model: relaunched, disposed: disposed)
    XCTAssertTrue(relaunched.pendingCommands.isEmpty)
    XCTAssertEqual(try app.cookingSessionRepository.evidence(id: session.id)?.facts.count,
                   rejectedInverse || queuedOutcome ? 2 : 1)
    let sidecar = directory.appendingPathComponent(restored.generation.uuidString)
      .appendingPathComponent(sceneID.uuidString).appendingPathComponent("History.sqlite.organization-pending.json")
    try assertUnreadableRecoveryIsPreserved(at: sidecar, model: relaunched, recipe: recipe)
  }

  private func assertRecoveredAvailability(_ resumed: OrganizationHistoryPresentation,
                                           model: CookingSessionPresentationModel, disposed: Bool) async {
    XCTAssertFalse(model.hasPendingDeliveryWork)
    if disposed { await resumed.open() }
    XCTAssertEqual(resumed.canUndo, !disposed)
    if !disposed {
      resumed.updateLocale(Locale(identifier: "en-US"))
      XCTAssertEqual(resumed.nativeUndoManager?.undoActionName, "Change Cooking Progress")
    }
    await resumed.disconnect()
  }

  func testPendingSessionCommandDisablesTheActualNativeUndoRoute() async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let instruction = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setInstruction(instruction.id, to: .completed, history: history))
    await model.delivery.waitForHistoryDelivery()
    XCTAssertTrue(try XCTUnwrap(history.nativeUndoManager).canUndo)
    // Public delivery preserves a refused intention for its normal retry owner.
    XCTAssertFalse(model.submitIndependentCommand(.progress(factID: .init(), sessionID: session.id,
      authoredAt: Date(), progress: SessionProgress(target: .ingredient(.init()), state: .ingredient(.accounted)))))
    XCTAssertFalse(model.pendingCommands.isEmpty)
    XCTAssertFalse(try XCTUnwrap(history.nativeUndoManager).canUndo)
    XCTAssertFalse(try XCTUnwrap(history.nativeUndoManager).canRedo)
    await history.disconnect()
  }

  func testOwnerRecoveryHoldsQueuedDraftEditUntilIndependentSessionDeliverySettles() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "OwnerSessionDeliveryQueue").defaults
    let firstOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-queue-tests:first")
    let secondOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-queue-tests:second")
    var observedOwner = firstOwner
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-queue-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { observedOwner }
    )
    let app = try AppRuntime.testing(.init(kitchenOwner: identity))
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let instruction = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setInstruction(instruction.id, to: .completed, history: history))
    await model.delivery.waitForHistoryDelivery()
    XCTAssertTrue(try XCTUnwrap(history.nativeUndoManager).canUndo)
    let pending = PendingCookingSessionCommand.progress(factID: .init(), sessionID: session.id,
      authoredAt: Date(), progress: SessionProgress(target: .ingredient(.init()), state: .ingredient(.accounted)))
    XCTAssertFalse(model.submitIndependentCommand(pending))
    XCTAssertEqual(model.pendingCommands, [pending])

    observedOwner = secondOwner
    await app.storeRefresh.revalidateOwner()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertFalse(model.setInstruction(instruction.id, to: .skipped))
    XCTAssertEqual(model.pendingCommands, [pending], "A rejected owner cannot even append independent work")
    history.enqueueDraftEdit(editor.id, command: .addInstructionSection)
    observedOwner = firstOwner
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    await history.waitForDraftCommands()
    XCTAssertEqual(model.pendingCommands, [pending])
    XCTAssertTrue(editor.session.instructionSections.isEmpty)

    let applied = expectation(description: "Session delivery settlement resumes the retained draft edit")
    withObservationTracking {
      _ = editor.session.instructionSections
    } onChange: { applied.fulfill() }
    _ = try app.cookingSessions.perform(.finish(.init(closureID: .init(), sessionID: session.id,
      finishedAt: Date(), hasMeaningfulDraft: false)))
    model.retryPendingCommands()
    XCTAssertTrue(model.pendingCommands.isEmpty)
    await fulfillment(of: [applied], timeout: 2)

    XCTAssertEqual(editor.session.instructionSections.count, 1)
    await history.disconnect()
  }

  func testHistoryRefreshDoesNotNavigateWhenFinishArrivesBeforeItsNotification() async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    let destination = model.navigation.destination
    _ = try app.cookingSessions.perform(.finish(.init(closureID: .init(), sessionID: session.id,
      finishedAt: Date(), hasMeaningfulDraft: false)))
    history.refresh()
    XCTAssertEqual(model.navigation.destination, destination)
    await history.disconnect()
  }

  func testStopResumeStartsFreshNativeHistoryAndOtherSceneStaysIndependent() async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let instruction = try XCTUnwrap(model.currentSession?.snapshot.instructionSections.first?.steps.first)
    let independent = app.organizationHistory.presentation(for: UUID())
    await independent.open()
    let organization = try XCTUnwrap(app.libraryModel.organization)
    let folder = Folder.ID()
    organization.perform { try $0.prepare(folder: .create(id: folder, name: "Meals", parentID: nil)) }
    await organization.move([recipe.id], to: folder, history: independent)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setInstruction(instruction.id, to: .completed, history: history))
    await model.delivery.waitForHistoryDelivery()
    XCTAssertTrue(model.stopCurrentSession())
    await app.organizationHistory.waitForReconciliation()
    XCTAssertFalse(history.canUndo)
    XCTAssertTrue(independent.canUndo)
    XCTAssertTrue(model.resumeCurrentSession())
    XCTAssertTrue(model.setInstruction(instruction.id, to: .skipped, history: history))
    await model.delivery.waitForHistoryDelivery()
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertTrue(manager.canUndo)
    manager.undo()
    await history.waitForNativeOperations()
    XCTAssertEqual(model.currentSession?.instructionProgress(for: instruction.id), .completed)
    XCTAssertFalse(history.canUndo)
    await history.disconnect()
    await independent.disconnect()
  }

  func testNativeProgressUndoPreservesNavigationAndReadingPreference() async throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let instruction = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setInstruction(instruction.id, to: .completed, history: history))
    await model.delivery.waitForHistoryDelivery()
    XCTAssertEqual(model.currentSession?.instructionProgress(for: instruction.id), .completed)
    let destination = model.navigation.destination
    let reading = model.readingPreferences
    history.updateLocale(Locale(identifier: "en-US"))
    let native = try RecipeOrganizationNativeFixture(history: history)
    defer { native.close() }
    XCTAssertTrue(native.focusText())
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertEqual(manager.undoActionName, "Change Cooking Progress")
    XCTAssertTrue(manager.canUndo)
    manager.undo()
    await history.waitForNativeOperations()
    XCTAssertEqual(model.currentSession?.instructionProgress(for: instruction.id), .open)
    XCTAssertEqual(model.navigation.destination, destination)
    XCTAssertEqual(model.readingPreferences, reading)
    XCTAssertTrue(native.textIsFirstResponder)
    XCTAssertTrue(manager.canRedo)
    manager.redo()
    await history.waitForNativeOperations()
    XCTAssertEqual(model.currentSession?.instructionProgress(for: instruction.id), .completed)
    await history.disconnect()
  }
  private func assertUnreadableRecoveryIsPreserved(at sidecar: URL,
                                                   model: CookingSessionPresentationModel,
                                                   recipe: StoredRecipe) throws {
    let unreadable = Data("unsupported recovery envelope".utf8)
    try unreadable.write(to: sidecar)
    XCTAssertEqual(model.delivery.checkHistory(), .unavailable)
    XCTAssertFalse(model.start(from: recipe))
    XCTAssertEqual(try Data(contentsOf: sidecar), unreadable)
  }

}

extension SessionProgressHistoryPresentationTests {
  func testDisplayingAvailabilityDoesNotReadHistoryAndStaleFinishPreservesTheDraft() throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.recipes.first)
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    model.updateCurrentEntryDraft(text: "Keep the zest", target: nil)
    let destination = model.navigation.destination
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent(String(repeating: "c", count: 64))
    let registry = try OrganizationHistoryRegistry(
      repository: CoreDataRecipeOrganizationRepository(modelContainer: app.modelContainer),
      organization: XCTUnwrap(app.libraryModel.organization), ownerID: app.ownerID,
      storeID: "availability", kitchenID: recipe.recipe.kitchenID, directory: directory)
    registry.installSessions(model, repository: app.cookingSessionRepository)
    let read = model.delivery.readPendingHistory
    var reads = 0
    model.delivery.readPendingHistory = {
      reads += 1
      return try read()
    }
    for _ in 0..<100 {
      XCTAssertFalse(model.hasPendingDeliveryWork)
      XCTAssertFalse(model.finishBlockedByEarlierWork)
    }
    XCTAssertEqual(reads, 0)

    let sidecar = directory.appendingPathComponent(registry.generation.uuidString)
      .appendingPathComponent(UUID().uuidString).appendingPathComponent("History.sqlite.organization-pending.json")
    try FileManager.default.createDirectory(at: sidecar.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([0xff]).write(to: sidecar)
    XCTAssertFalse(model.hasPendingDeliveryWork, "The displayed state can lag another window")
    XCTAssertFalse(model.finishDiscardingCurrentEntryDraft())
    XCTAssertGreaterThan(reads, 0)
    XCTAssertEqual(model.currentEntryDraft?.text, "Keep the zest")
    XCTAssertTrue(model.hasPendingDeliveryWork)
    try FileManager.default.removeItem(at: sidecar)
    model.reloadAfterExternalStoreChange()
    XCTAssertFalse(model.hasPendingDeliveryWork)
    XCTAssertEqual(model.navigation.destination, destination)
  }
}
