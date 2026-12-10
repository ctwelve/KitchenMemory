// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class SessionDispositionAndEntryHistoryTests: XCTestCase {
  func testEarlierInlineCompletionCannotSettleALaterSaveInTheSameEditor() {
    let original = SessionEntry(id: .init(), target: nil, text: "Before")
    let current = SessionEntry(id: original.id, target: nil, text: "Saved")
    var edit = CookingSessionInlineEntryEdit(entryID: original.id)
    edit.updateText(current.text, comparedTo: original)
    let earlier = edit.beginSave()
    let later = edit.beginSave()

    XCTAssertFalse(edit.completeSave(of: earlier, accepted: true))
    edit.updateText(original.text, comparedTo: original)
    XCTAssertFalse(edit.completeSave(of: later, accepted: true))
    XCTAssertEqual(edit.displayed(over: current), original)
  }

  func testSceneRetryCompletesTheOriginalInlineEntrySave() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let sessionID = try XCTUnwrap(model.currentSessionID)
    model.updateCurrentEntryDraft(text: "Before", target: nil)
    XCTAssertTrue(model.submitCurrentEntryDraft())
    let entry = try XCTUnwrap(model.currentSession?.entries.first)
    let repository = app.cookingSessionRepository
    let kitchenID = try XCTUnwrap(repository.evidence(id: sessionID)?.roots.first?.kitchenID)
    let boundary = InterruptedProgressHistoryRepository(
      SwiftDataRecipeOrganizationRepository(modelContainer: app.modelContainer))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let registry = try OrganizationHistoryRegistry(repository: boundary,
      organization: XCTUnwrap(app.libraryModel.organization), ownerID: app.ownerID,
      storeID: "inline-entry-recovery-test",
      kitchenID: kitchenID, directory: directory.appendingPathComponent(String(repeating: "a", count: 64)))
    registry.installSessions(model, repository: repository)
    let history = registry.presentation(for: UUID())
    await history.open()
    var edit = CookingSessionInlineEntryEdit(entryID: entry.id)
    edit.updateText("Saved", comparedTo: entry)
    boundary.failNextAcceptance = true
    var completed = false
    XCTAssertTrue(model.saveInlineEntry(edit, history: history) { completed = $0 })
    await model.delivery.waitForHistoryDelivery()
    XCTAssertEqual(history.pendingSessionID, sessionID)
    XCTAssertFalse(completed)

    await history.retry()

    XCTAssertNil(history.pendingSessionID)
    XCTAssertTrue(completed)
    XCTAssertEqual(try repository.evidence(id: sessionID)?.facts.count, 2)
    await history.disconnect()
  }

  func testReturningToOldEntryValuesDuringSaveKeepsBothNewerEdits() {
    let old = SessionEntry(id: .init(), target: nil, text: "10 minutes")
    let accepted = SessionEntry(id: old.id, target: .instruction(.init()), text: "15 minutes")
    var edit = CookingSessionInlineEntryEdit(entryID: old.id)
    edit.updateText(accepted.text, comparedTo: old)
    edit.updateTarget(accepted.target, comparedTo: old)
    let submitted = edit.beginSave()

    edit.updateText(old.text, comparedTo: old)
    edit.updateTarget(old.target, comparedTo: old)

    XCTAssertFalse(edit.completeSave(of: submitted, accepted: true))
    XCTAssertTrue(edit.hasChanges)
    XCTAssertEqual(edit.displayed(over: accepted), old)
  }

  func testInlineEditKeepsOnlyAuthoredDeltasAndCanExplicitlyClearATarget() {
    let entryID = SessionEntry.ID()
    let anchor = SessionProgressTarget.instruction(.init())
    let initial = SessionEntry(id: entryID, target: nil, text: "Cafe\u{301}")
    let changedElsewhere = SessionEntry(id: entryID, target: anchor, text: initial.text)
    var draft = CookingSessionInlineEntryEdit(entryID: entryID)
    draft.updateText("Café", comparedTo: initial)
    XCTAssertTrue(draft.hasChanges, "Canonically equivalent authored text can still have different bytes")
    XCTAssertEqual(draft.displayed(over: changedElsewhere).target, anchor)
    XCTAssertEqual(Array(draft.displayed(over: changedElsewhere).text.utf8), Array("Café".utf8))
    draft.updateTarget(nil, comparedTo: changedElsewhere)
    XCTAssertNil(draft.displayed(over: changedElsewhere).target)
    draft.updateText(changedElsewhere.text, comparedTo: changedElsewhere)
    draft.updateTarget(anchor, comparedTo: changedElsewhere)
    XCTAssertFalse(draft.hasChanges)
  }

  func testUntouchedInlineEditorFollowsUndoAndSavePreservesRedo() async throws {
    for targetOnly in [false, true] {
      let app = try startedApp()
      let model = app.sessionModel
      let history = app.organizationHistory.presentation(for: UUID())
      await history.open()
      model.updateCurrentEntryDraft(text: "10 minutes", target: nil)
      XCTAssertTrue(model.submitCurrentEntryDraft(history: history))
      await model.delivery.waitForHistoryDelivery()
      let session = try XCTUnwrap(model.currentSession)
      let entry = try XCTUnwrap(session.entries.first)
      let instruction = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first?.id)
      if targetOnly {
        XCTAssertTrue(model.retargetEntry(entry.id, to: .instruction(instruction), history: history))
      } else {
        XCTAssertTrue(model.reviseEntry(entry.id, text: "15 minutes", target: nil, history: history))
      }
      await model.delivery.waitForHistoryDelivery()
      let changed = try XCTUnwrap(model.currentSession?.entries.first)
      let edit = CookingSessionInlineEntryEdit(entryID: changed.id)
      XCTAssertFalse(edit.hasChanges)
      XCTAssertTrue(history.canUndo)

      await history.undo()
      let current = try XCTUnwrap(model.currentSession?.entries.first)
      XCTAssertEqual(current, entry)
      XCTAssertEqual(edit.displayed(over: current), entry)
      let factCount = try app.cookingSessionRepository.evidence(id: session.id)?.facts.count
      XCTAssertTrue(model.saveInlineEntry(edit, history: history))
      await model.delivery.waitForHistoryDelivery()
      XCTAssertEqual(try app.cookingSessionRepository.evidence(id: session.id)?.facts.count, factCount)
      XCTAssertTrue(history.canRedo)
      await history.redo()
      XCTAssertEqual(model.currentSession?.entries, [changed])
      await history.disconnect()
    }
  }

  func testRetainedWithdrawalAfterRelaunchPreservesTheNewerDraft() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let organization = try XCTUnwrap(app.libraryModel.organization)
    let testDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let directory = testDirectory.appendingPathComponent(String(repeating: "a", count: 64))
    defer { try? FileManager.default.removeItem(at: testDirectory) }
    let boundary = InterruptedProgressHistoryRepository(
      SwiftDataRecipeOrganizationRepository(modelContainer: app.modelContainer))
    let repo = app.cookingSessionRepository
    let kitchenID = try XCTUnwrap(repo.evidence(id: sessionID)?.roots.first?.kitchenID)
    let sceneID = UUID()
    let registry = try OrganizationHistoryRegistry(repository: boundary, organization: organization,
      ownerID: app.ownerID, storeID: "entry-recovery-test", kitchenID: kitchenID, directory: directory)
    registry.installSessions(model, repository: repo)
    let history = registry.presentation(for: sceneID)
    await history.open()
    model.updateCurrentEntryDraft(text: "submitted wording", target: nil)
    XCTAssertTrue(model.submitCurrentEntryDraft(history: history))
    await model.delivery.waitForHistoryDelivery()
    let entryID = try XCTUnwrap(model.currentSession?.entries.first?.id)
    boundary.failNextAcceptance = true
    XCTAssertTrue(model.withdrawEntry(entryID, history: history))
    await model.delivery.waitForHistoryDelivery()
    model.updateCurrentEntryDraft(text: "  a newer draft ✍️ ", target: nil)
    let draft = model.currentEntryDraft
    XCTAssertEqual(history.pendingSessionID, sessionID)
    await history.disconnect()

    let restored = try OrganizationHistoryRegistry(repository: boundary, organization: organization,
      ownerID: app.ownerID, storeID: "entry-recovery-test", kitchenID: kitchenID, directory: directory)
    let relaunched = CookingSessionPresentationModel(sessions: app.cookingSessions, store: model.store)
    restored.installSessions(relaunched, repository: repo)
    let resumed = restored.presentation(for: sceneID)
    await restored.recoverRetainedSessionHistory()
    XCTAssertEqual(relaunched.currentSession?.entries, [])
    XCTAssertEqual(relaunched.currentEntryDraft, draft)
    XCTAssertEqual(try repo.evidence(id: sessionID)?.facts.count, 2)
    await resumed.undo()
    XCTAssertEqual(relaunched.currentSession?.entries.map(\.id), [entryID])
    XCTAssertEqual(relaunched.currentEntryDraft, draft)
    await resumed.disconnect()
  }

  func testNewDispositionCannotOvertakeAReservedNativeSessionInverse() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setOutcome(.coarse(.great), history: history))
    await model.delivery.waitForHistoryDelivery()
    let manager = try XCTUnwrap(history.nativeUndoManager)
    XCTAssertTrue(manager.canUndo)
    manager.undo()
    XCTAssertFalse(model.deleteSession(sessionID, history: history))
    await history.waitForNativeOperations()
    XCTAssertNil(model.currentSession?.outcome)
    XCTAssertEqual(try app.cookingSessionRepository.evidence(id: sessionID)?.deletions.count, 0)
    await history.disconnect()
  }

  func testDispositionAndEntryCannotOvertakeAnEarlierOrdinaryPendingCommand() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    let invalid = PendingCookingSessionCommand.progress(factID: .init(), sessionID: sessionID,
      authoredAt: Date(), progress: .init(target: .ingredient(.init()), state: .ingredient(.accounted)))
    XCTAssertFalse(model.submitIndependentCommand(invalid))
    model.updateCurrentEntryDraft(text: "a later draft", target: nil)
    XCTAssertFalse(model.deleteSession(sessionID, history: history))
    XCTAssertFalse(model.submitCurrentEntryDraft(history: history))
    XCTAssertEqual(model.pendingCommands, [invalid])
    XCTAssertEqual(model.currentEntryDraft?.text, "a later draft")
    XCTAssertEqual(try app.cookingSessionRepository.evidence(id: sessionID)?.deletions.count, 0)
    XCTAssertEqual(try app.cookingSessionRepository.evidence(id: sessionID)?.facts.count, 0)
    await history.disconnect()
  }

  func testUndoRestoreHidesTheSelectedSessionWithoutNavigatingOrConsumingItsDraft() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let id = try XCTUnwrap(model.currentSessionID)
    let target = try XCTUnwrap(model.currentSession?.snapshot.instructionSections.first?.steps.first?.id)
    model.updateCurrentEntryDraft(text: "  Keep this note 🥣  ", target: .instruction(target))
    let draft = model.currentEntryDraft
    XCTAssertTrue(model.deleteSession(id))
    let consent = try XCTUnwrap(model.deletionConsent(for: id))
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.restoreSession(id, history: history, observed: consent))
    await model.delivery.waitForHistoryDelivery()
    XCTAssertTrue(model.isShowingDeletedItems)
    XCTAssertTrue(model.selectSession(id))
    let destination = model.navigation.destination
    let reading = model.readingPreferences

    await history.undo()
    XCTAssertEqual(model.navigation.destination, destination)
    XCTAssertTrue(model.displayedSessionIsDeleted)
    XCTAssertNil(model.currentSession)
    XCTAssertEqual(model.currentEntryDraft, draft)
    XCTAssertEqual(model.readingPreferences, reading)

    await history.redo()
    XCTAssertEqual(model.navigation.destination, destination)
    XCTAssertFalse(model.displayedSessionIsDeleted)
    XCTAssertEqual(model.currentSession?.id, id)
    XCTAssertEqual(model.currentEntryDraft, draft)
    await history.disconnect()
  }

  func testEntryInverseWaitsForDirtyInlineEditorAndNeverChangesDifferentComposerDraft() async throws {
    let app = try startedApp()
    let model = app.sessionModel
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    model.updateCurrentEntryDraft(text: "10 minutes", target: nil)
    XCTAssertTrue(model.submitCurrentEntryDraft(history: history))
    await model.delivery.waitForHistoryDelivery()
    let id = try XCTUnwrap(model.currentSession?.entries.first?.id)
    XCTAssertNil(model.currentEntryDraft)
    model.updateCurrentEntryDraft(text: "  Write this next 📝  ", target: nil)
    let draft = model.currentEntryDraft
    let destination = model.navigation.destination
    history.editingEntrySessionID = sessionID
    history.editingEntryID = id
    history.refreshAvailability()
    XCTAssertFalse(history.canUndo)
    await history.undo()
    XCTAssertEqual(model.currentSession?.entries.map(\.id), [id])

    history.editingEntrySessionID = nil
    history.editingEntryID = nil
    history.refreshAvailability()
    XCTAssertTrue(history.canUndo)
    await history.undo()
    XCTAssertEqual(model.currentSession?.entries, [])
    XCTAssertEqual(model.currentEntryDraft, draft)
    await history.redo()
    XCTAssertEqual(model.currentSession?.entries.map(\.id), [id])
    XCTAssertEqual(model.currentEntryDraft, draft)
    XCTAssertEqual(model.navigation.destination, destination)
    await history.disconnect()
  }

  private func startedApp() throws -> PreparedApp {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    app.sessionModel.loadIfNeeded()
    XCTAssertTrue(app.sessionModel.start(from: try XCTUnwrap(app.libraryModel.recipes.first)))
    return app
  }
}
