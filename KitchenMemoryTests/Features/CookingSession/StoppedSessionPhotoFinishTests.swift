// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreGraphics
import Foundation
import ImageIO
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class StoppedSessionPhotoFinishTests: XCTestCase {
  func testSceneRetryCompletesTheOriginalCaptionSave() async throws {
    try await verifyRetriedCaptionSave(usingRegistry: false)
  }

  func testRegistryRecoveryCompletesTheOriginalCaptionSave() async throws {
    try await verifyRetriedCaptionSave(usingRegistry: true)
  }

  private func verifyRetriedCaptionSave(usingRegistry: Bool) async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let input = try SessionPhotoInput(jpeg: jpeg(), caption: "Before")
    _ = try app.cookingSessions.attachPhotos([input], intention: .init(id: .init(),
      sessionID: sessionID, authoredAt: Date()))
    let boundary = InterruptedProgressHistoryRepository(
      CoreDataRecipeOrganizationRepository(modelContainer: app.modelContainer))
    let repo = app.cookingSessionRepository
    let kitchenID = try XCTUnwrap(repo.evidence(id: sessionID)?.roots.first?.kitchenID)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let registry = try OrganizationHistoryRegistry(repository: boundary,
      organization: XCTUnwrap(app.libraryModel.organization), ownerID: app.ownerID,
      storeID: "caption-recovery-test", kitchenID: kitchenID,
      directory: directory.appendingPathComponent(String(repeating: "a", count: 64)))
    registry.installSessions(model, repository: repo)
    let history = registry.presentation(for: UUID())
    await history.open()
    boundary.failNextAcceptance = true
    var completions: [Bool] = []
    let save = SessionPhotoHistoryOperation.changeCaption(input.photo.id, from: "Before", replacement: "Saved")
    XCTAssertTrue(model.submitPhotoHistory(save, sessionID: sessionID, history: history) { completions.append($0) })
    await model.delivery.waitForHistoryDelivery()
    XCTAssertEqual(history.pendingSessionID, sessionID)
    XCTAssertTrue(completions.isEmpty)

    if usingRegistry { await registry.recoverRetainedSessionHistory() } else { await history.retry() }

    XCTAssertNil(history.pendingSessionID)
    await history.reconcile()
    XCTAssertFalse(history.failed)
    XCTAssertEqual(completions, [true])
    let alreadyCurrent = SessionPhotoHistoryOperation.changeCaption(input.photo.id, from: "Saved", replacement: "Saved")
    XCTAssertTrue(model.submitPhotoHistory(alreadyCurrent, sessionID: sessionID, history: history) {
      completions.append($0)
    })
    await model.delivery.waitForHistoryDelivery()
    XCTAssertEqual(completions, [true, true])
    XCTAssertEqual(try repo.evidence(id: sessionID)?.facts.count, 2)
    await history.disconnect()
  }

  func testStalePhotoEditAsksForReviewWithoutOfferingToRetryTheRejectedSave() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let input = try SessionPhotoInput(jpeg: jpeg(), caption: "Current caption")
    _ = try app.cookingSessions.attachPhotos([input], intention: .init(id: .init(),
      sessionID: sessionID, authoredAt: Date()))
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    var saved = true
    let operation = SessionPhotoHistoryOperation.changeCaption(input.photo.id, from: "Older caption",
      replacement: "My draft")
    XCTAssertTrue(model.submitPhotoHistory(operation, sessionID: sessionID, history: history) { saved = $0 })
    await model.delivery.waitForHistoryDelivery()

    XCTAssertFalse(saved)
    XCTAssertEqual(model.issue, .photoMetadataConsentChanged)
    XCTAssertEqual(model.issue?.canRetry, false)
    XCTAssertFalse(history.failed)
    XCTAssertEqual(model.currentSession?.photos, [input.photo])
    await history.disconnect()
  }

  func testLatePickerResultSurvivesRemoteFinishButCannotRepopulateResetStaging() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let sessionID = try XCTUnwrap(model.currentSessionID)
    defer { try? model.delivery.photoStore?.reset() }
    let photo = try SessionPhotoInput(jpeg: jpeg())
    let expired = try XCTUnwrap(model.delivery.beginPhotoImport(sessionID))
    try model.delivery.prepareForKitchenReset()
    let current = try XCTUnwrap(model.delivery.beginPhotoImport(sessionID))

    XCTAssertFalse(try model.delivery.receivePhotoImport(expired, sessionID: sessionID, at: Date()) {
      XCTFail("A stale picker cannot prepare or publish a result")
      return .init(inputs: [photo], failed: 0)
    })
    XCTAssertTrue(model.delivery.photoBatches.isEmpty)

    _ = try app.cookingSessions.perform(.finish(.init(closureID: .init(), sessionID: sessionID,
      finishedAt: Date(), hasMeaningfulDraft: false)))
    model.reloadAfterExternalStoreChange()
    XCTAssertTrue(try model.delivery.receivePhotoImport(current, sessionID: sessionID, at: Date()) {
      .init(inputs: [photo], failed: 0)
    })
    let batch = try XCTUnwrap(model.delivery.photoBatches.first)
    XCTAssertEqual(batch.sessionID, sessionID)
    XCTAssertEqual(try model.delivery.photoStore?.inputs(for: batch), [photo])
  }

  func testPhotoConflictRetiresUnwrittenFinishAndAllowsResolutionBeforeFreshFinish() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let sessionID = try XCTUnwrap(model.currentSessionID)
    let input = try SessionPhotoInput(jpeg: jpeg(), caption: "Original")
    let attach = SessionFactIntention(id: .init(), sessionID: sessionID, authoredAt: Date())
    _ = try app.cookingSessions.attachPhotos([input], intention: attach)
    model.reloadAfterExternalStoreChange()
    let history = app.organizationHistory.presentation(for: UUID())
    await history.open()
    XCTAssertTrue(model.setOutcome(.coarse(.great), history: history))
    await model.delivery.waitForHistoryDelivery()
    await app.organizationHistory.waitForReconciliation()
    XCTAssertTrue(history.canUndo)
    let repository = app.cookingSessionRepository
    let kitchenID = try XCTUnwrap(repository.evidence(id: sessionID)?.roots.first?.kitchenID)
    var selected = input.photo
    selected.caption = "Reviewed"
    let replacement = SessionPhotoReplacement(id: input.photo.id, photo: selected)
    let alternatives = [replacement, .init(id: input.photo.id, photo: nil)]
    let facts = try alternatives.map { value in
      try concurrentSessionFact(sessionID: sessionID, kitchenID: kitchenID, head: attach.id,
        kind: .sessionPhoto, target: nil, payload: .sessionPhoto(.change([value])))
    }
    for fact in facts { try repository.append(.activity(fact)) }

    XCTAssertFalse(model.finishCurrentSession())
    XCTAssertTrue(model.pendingCommands.isEmpty)
    await app.organizationHistory.waitForReconciliation()
    let resolution = SessionPhotoConflictResolution(replacement: replacement, observedFactIDs: facts.map(\.id))
    XCTAssertTrue(model.resolvePhotoConflict(resolution, in: sessionID))
    XCTAssertEqual(model.currentSession?.photos, [selected])
    XCTAssertEqual(try repository.evidence(id: sessionID)?.closures.count, 0)
    XCTAssertEqual(try app.cookingSessions.photoBytes(selected, sessionID: sessionID), input.jpeg)
    await app.organizationHistory.waitForReconciliation()
    XCTAssertFalse(history.canUndo)
    XCTAssertFalse(history.canRedo)

    XCTAssertTrue(model.finishCurrentSession())
    XCTAssertEqual(try repository.evidence(id: sessionID)?.closures.count, 1)
    await history.disconnect()
  }

  func testCompletingPendingPhotoWorkResumesAStoppedCookBeforeAttachmentAndFinish() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(
      title: "Soup", ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let id = try XCTUnwrap(model.currentSessionID)
    defer { try? model.delivery.photoStore?.reset() }
    let input = try SessionPhotoInput(jpeg: jpeg(), caption: "Before serving")
    try model.delivery.stagePhotos([input], sessionID: id, failed: 0, at: Date())
    XCTAssertTrue(model.stopCurrentSession())
    var completed = false

    model.completePendingPhotoWork(sessionID: id, history: nil) { completed = $0 }

    XCTAssertTrue(completed)
    XCTAssertEqual(model.currentSession?.photos, [input.photo])
    XCTAssertTrue(model.finishCurrentSession())
    guard case let .session(finished)? = try app.cookingSessions.session(id: id) else {
      XCTFail("Expected the original cook")
      return
    }
    XCTAssertEqual(finished.lifecycle, .finished)
    XCTAssertEqual(finished.photos, [input.photo])
  }

  func testInterruptedPhotoTransferReusesTheAcceptedContinuationAfterRelaunch() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let staging = directory.appendingPathComponent("Photos")
    let interruptedStaging = directory.appendingPathComponent("Interrupted")
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = VolatileCookingSessionPresentationStore()
    let service = PhotoContinuationInterruption(app.cookingSessions)
    let model = CookingSessionPresentationModel(sessions: service, store: store,
      photoStore: SessionPhotoStagingStore(directory: staging))
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let source = try XCTUnwrap(model.currentSession)
    let step = try XCTUnwrap(source.snapshot.instructionSections.first?.steps.first?.id)
    let photo = try SessionPhotoInput(jpeg: jpeg(), caption: "  Simmering 🥣  ", target: .instruction(step))
    try model.delivery.stagePhotos([photo], sessionID: source.id, failed: 0, at: Date())
    let batch = try XCTUnwrap(model.delivery.photoBatches.first)
    _ = try app.cookingSessions.perform(.finish(.init(closureID: .init(),
      sessionID: source.id, finishedAt: Date(), hasMeaningfulDraft: false)))
    model.reloadAfterExternalStoreChange()
    service.afterContinuation = {
      try FileManager.default.moveItem(at: staging, to: interruptedStaging)
    }

    XCTAssertFalse(model.continueWithPendingPhotos(batch.id, from: source.id))
    XCTAssertTrue(model.pendingCommands.isEmpty, "The Continuation root was accepted")
    let accepted = try XCTUnwrap(service.createdContinuation)
    try FileManager.default.moveItem(at: interruptedStaging, to: staging)
    let reopenedPhotoStore = SessionPhotoStagingStore(directory: staging)
    let reopened = CookingSessionPresentationModel(sessions: app.cookingSessions, store: store,
      photoStore: reopenedPhotoStore)
    reopened.loadIfNeeded()
    XCTAssertEqual(try reopenedPhotoStore.inputs(for: XCTUnwrap(reopenedPhotoStore.load().first)), [photo])

    XCTAssertTrue(reopened.continueWithPendingPhotos(batch.id, from: source.id))
    XCTAssertEqual(reopened.currentSessionID, accepted.id)
    XCTAssertEqual(reopened.currentSession?.startedAt, accepted.startedAt)
    let sessions = try app.cookingSessions.sessions().compactMap { result -> CookingSessionProjection? in
      guard case let .session(session) = result, session.sourceSessionID == source.id else { return nil }
      return session
    }
    XCTAssertEqual(sessions.map(\.id), [accepted.id])
    let transferred = try XCTUnwrap(reopenedPhotoStore.load().first)
    let mappedStep = try XCTUnwrap(accepted.snapshot.instructionSections.first?.steps.first?.id)
    XCTAssertEqual(transferred.sessionID, accepted.id)
    let retained = try XCTUnwrap(reopenedPhotoStore.inputs(for: transferred).first)
    XCTAssertEqual(retained.photo.id, photo.photo.id)
    XCTAssertEqual(retained.photo.caption, photo.photo.caption)
    XCTAssertEqual(retained.photo.target, .instruction(mappedStep))
    XCTAssertEqual(retained.photo.sourceSessionID, source.id)
    XCTAssertEqual(retained.jpeg, photo.jpeg)
  }

  private func jpeg() throws -> Data {
    let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
      bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(red: 0.5, green: 0.25, blue: 0.1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    let output = NSMutableData()
    let writer = try XCTUnwrap(CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil))
    CGImageDestinationAddImage(writer, try XCTUnwrap(context.makeImage()), nil)
    XCTAssertTrue(CGImageDestinationFinalize(writer))
    return output as Data
  }
}

@MainActor
private final class PhotoContinuationInterruption: CookingSessionServing {
  let base: CookingSessions
  var afterContinuation: () throws -> Void = {}
  private(set) var createdContinuation: CookingSessionProjection?

  init(_ base: CookingSessions) { self.base = base }

  func history() throws -> CookingSessionHistoryRead { try base.history() }
  func sessions() throws -> [SessionProjectionResult] { try base.sessions() }
  func sessions(for recipeID: Recipe.ID) throws -> [SessionProjectionResult] { try base.sessions(for: recipeID) }
  func unresolvedDeletionIDs(for sessionID: CookingSession.ID) throws -> [SessionDeletion.ID] {
    try base.unresolvedDeletionIDs(for: sessionID)
  }
  func start(_ intention: StartCookingSessionIntention) throws -> CookingSessionCommandResult {
    try base.start(intention)
  }
  func perform(_ intention: CookingSessionIntention) throws -> CookingSessionCommandResult {
    let result = try base.perform(intention)
    if case .continueSession = intention, case let .accepted(session) = result {
      createdContinuation = session
      try afterContinuation()
    }
    return result
  }
}

extension StoppedSessionPhotoFinishTests {
  func testApprovedPhotoCannotOvertakeUnreadableHistoryAndRetriesExactlyOnce() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup",
      ingredientLines: [], instructionLines: ["Simmer"]))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let id = try XCTUnwrap(model.currentSessionID)
    let store = try XCTUnwrap(model.delivery.photoStore)
    defer { try? store.reset() }
    let input = try SessionPhotoInput(jpeg: jpeg())
    try model.delivery.stagePhotos([input], sessionID: id, failed: 0, at: Date())
    let batch = try XCTUnwrap(model.delivery.photoBatches.first)
    try store.approve(batch.id)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent(String(repeating: "b", count: 64))
    let registry = try OrganizationHistoryRegistry(
      repository: CoreDataRecipeOrganizationRepository(modelContainer: app.modelContainer),
      organization: XCTUnwrap(app.libraryModel.organization), ownerID: app.ownerID,
      storeID: "photo-retry", kitchenID: recipe.recipe.kitchenID, directory: directory)
    registry.installSessions(model, repository: app.cookingSessionRepository)
    let sidecar = directory.appendingPathComponent(registry.generation.uuidString)
      .appendingPathComponent(UUID().uuidString).appendingPathComponent("History.sqlite.organization-pending.json")
    try FileManager.default.createDirectory(at: sidecar.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data([0xff]).write(to: sidecar)

    model.reloadAfterExternalStoreChange()
    model.retryPendingCommands()
    XCTAssertEqual(try store.load().first?.phase, .approved)
    XCTAssertEqual(model.currentSession?.photos, [])
    XCTAssertFalse(model.delivery.canDiscardCaptionsBeforeFinish(in: id))
    try FileManager.default.removeItem(at: sidecar)
    XCTAssertFalse(model.delivery.canBeginExclusiveWork())
    XCTAssertFalse(model.delivery.canDiscardCaptionsBeforeFinish(in: .init()))
    XCTAssertTrue(model.delivery.canDiscardCaptionsBeforeFinish(in: id))
    model.retryPendingCommands()
    model.retryPendingCommands()
    XCTAssertTrue(try store.load().isEmpty)
    XCTAssertEqual(try app.cookingSessionRepository.evidence(id: id)?.facts.count, 1)
    XCTAssertEqual(model.currentSession?.photos, [input.photo])
  }
}
