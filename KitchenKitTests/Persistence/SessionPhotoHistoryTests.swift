// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit
import XCTest

@MainActor
final class SessionPhotoHistoryTests: XCTestCase {
  func testLostReplyUsesReceiptBeforeRemovingTheStagedBatch() async throws {
    let fixture = try ProgressHistoryFixture()
    defer { fixture.base.removeFiles() }
    let boundary = ControlledHistoryRepository(fixture.base.repository)
    let store = SessionPhotoStagingStore(directory: fixture.base.directory.appendingPathComponent("PhotoStage"))
    let initial = try SessionPhotoInput(jpeg: makeSessionPhotoJPEGFixture(), caption: "Recipe correction")
    let batch = try store.stage([initial], sessionID: fixture.id, failedSelections: 1, at: Date())
    let history = RecipeOrganizationHistory(repository: boundary, photoStaging: store)
    try await history.open(scope: fixture.base.scope, historyURL: fixture.base.historyURL)
    boundary.loseNextReply = true
    boundary.withholdReceipts = true
    let unresolved = try await history.photos(fixture.id, operation: .attach(batch))
    guard case .unresolved = unresolved else {
      XCTFail("The acceptance reply was lost")
      return
    }
    XCTAssertEqual(try store.load(), [batch])
    XCTAssertEqual(try fixture.repository.evidence(id: fixture.id)?.facts.count, 1)
    await history.close()
    boundary.withholdReceipts = false
    try await history.open(scope: fixture.base.scope, historyURL: fixture.base.historyURL)
    XCTAssertTrue(try store.load().isEmpty)
    XCTAssertEqual(try fixture.repository.evidence(id: fixture.id)?.facts.count, 1)
    XCTAssertEqual(try fixture.session().photos, [initial.photo])
    assertOrganizationHistoryAccepted(await history.undo())
    XCTAssertTrue(try fixture.session().photos.isEmpty)
    await history.close()
  }

  func testExternalPhotoCaptionRetiresEarlierInterleavedHistoryWithoutOverwritingItsChange() async throws {
    let fixture = try ProgressHistoryFixture()
    defer { fixture.base.removeFiles() }
    let store = SessionPhotoStagingStore(directory: fixture.base.directory.appendingPathComponent("PhotoStage"))
    let input = try SessionPhotoInput(jpeg: makeSessionPhotoJPEGFixture(), caption: "Original")
    let batch = try store.stage([input], sessionID: fixture.id, failedSelections: 0, at: Date())
    let history = RecipeOrganizationHistory(repository: fixture.base.repository, photoStaging: store)
    try await history.open(scope: fixture.base.scope, historyURL: fixture.base.historyURL)
    assertOrganizationHistoryAccepted(try await history.photos(fixture.id, operation: .attach(batch)))
    assertOrganizationHistoryAccepted(try await history.progress(fixture.id, to: fixture.completed))
    assertOrganizationHistoryAccepted(try await history.photos(fixture.id,
      operation: .revise(input.photo.id, caption: "In this scene", target: nil)))
    _ = try fixture.sessions.revisePhoto(input.photo.id, caption: "On another device", target: nil,
      intention: .init(id: .init(), sessionID: fixture.id, authoredAt: Date()))
    let refused = await history.undo()
    XCTAssertEqual(refused, .rejected)
    XCTAssertFalse(try XCTUnwrap(history.session).status.canRedo)
    XCTAssertEqual(try fixture.session().photos.first?.caption, "On another device")
    XCTAssertEqual(try fixture.progress(), .instruction(.completed))
    await history.close()
  }

  func testBatchOwnsOneGroupAndRecoversExactOwnersAcrossReopen() async throws {
    let fixture = try ProgressHistoryFixture()
    defer { fixture.base.removeFiles() }
    let store = SessionPhotoStagingStore(directory: fixture.base.directory.appendingPathComponent("PhotoStage"))
    let jpeg = try makeSessionPhotoJPEGFixture()
    let first = try SessionPhotoInput(jpeg: jpeg, caption: "  Café  ", target: fixture.completed.target)
    let second = try SessionPhotoInput(jpeg: jpeg)
    let batch = try store.stage([first, second], sessionID: fixture.id, failedSelections: 0, at: Date())
    let history = RecipeOrganizationHistory(repository: fixture.base.repository, photoStaging: store)
    try await history.open(scope: fixture.base.scope, historyURL: fixture.base.historyURL)
    assertOrganizationHistoryAccepted(try await history.photos(fixture.id, operation: .attach(batch)))
    XCTAssertTrue(history.withheldActions(editingPhotoSession: fixture.id, editingPhoto: second.photo.id).undo)
    XCTAssertFalse(history.withheldActions(editingPhotoSession: fixture.id, editingPhoto: .init()).undo)
    XCTAssertFalse(history.withheldActions(editingPhotoSession: .init(), editingPhoto: first.photo.id).undo)
    assertOrganizationHistoryAccepted(try await history.photos(fixture.id,
      operation: .revise(first.photo.id, caption: "Changed", target: nil)))
    assertOrganizationHistoryAccepted(await history.undo())
    XCTAssertEqual(Set(try fixture.session().photos.map(\.id)), [first.photo.id, second.photo.id])
    assertOrganizationHistoryAccepted(await history.undo())
    XCTAssertTrue(try fixture.session().photos.isEmpty)
    XCTAssertEqual(try fixture.repository.evidence(id: fixture.id)?.facts.count, 4)
    await history.close()
    try await history.open(scope: fixture.base.scope, historyURL: fixture.base.historyURL)
    assertOrganizationHistoryAccepted(await history.redo())
    XCTAssertTrue(try fixture.session().photos.contains(first.photo))
    XCTAssertEqual(try fixture.sessions.photoBytes(first.photo, sessionID: fixture.id), jpeg)
    XCTAssertEqual(try fixture.sessions.photoBytes(second.photo, sessionID: fixture.id), jpeg)
    assertOrganizationHistoryAccepted(await history.redo())
    XCTAssertEqual(try fixture.session().photos.first { $0.id == first.photo.id }?.caption, "Changed")
    await history.close()
  }
}

extension ControlledHistoryRepository: SessionPhotoHistoryRepository {
  func prepareHistoryPhoto(_ sessionID: CookingSession.ID, operation: SessionPhotoHistoryOperation,
                           in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    try base.prepareHistoryPhoto(sessionID, operation: operation, in: scope)
  }

  func acceptPhotoHistory(_ delivery: RecipeOrganizationHistoryDelivery, inputs: [SessionPhotoInput])
    throws -> RecipeOrganizationHistoryReceipt {
    let receipt = try base.acceptPhotoHistory(delivery, inputs: inputs)
    if loseNextReply { loseNextReply = false; throw CocoaError(.fileReadUnknown) }
    return receipt
  }
}
