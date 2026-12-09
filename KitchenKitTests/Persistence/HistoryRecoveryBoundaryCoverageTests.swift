// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenKit
import UndoKit
import XCTest

@MainActor
final class HistoryRecoveryBoundaryCoverageTests: XCTestCase {
  func testPhotoRecoveryRefusesABatchWithAReplacedFactIdentity() async throws {
    let fixture = try ProgressHistoryFixture()
    defer { fixture.base.removeFiles() }
    let repository = fixture.base.repository
    let scope = fixture.base.scope
    let store = SessionPhotoStagingStore(directory: fixture.base.directory.appendingPathComponent("PhotoStage"))
    let photo = try SessionPhotoInput(jpeg: makeSessionPhotoJPEGFixture(), caption: "Soup")
    let batch = try store.stage([photo], sessionID: fixture.id, failedSelections: 0, at: Date())
    let change = try XCTUnwrap(repository.prepareHistoryPhoto(fixture.id, operation: .attach(batch), in: scope))
    let history = RecipeOrganizationHistory(repository: repository, photoStaging: store)
    try await history.open(scope: scope, historyURL: fixture.base.historyURL)
    let identity = try XCTUnwrap(history.session?.configuration?.scope)
    let token = HistoryToken(scope: identity, generation: UUID(), sequence: 1, command: UUID())
    let exact = try repository.prepareHistoryDelivery(change, memberID: UUID(), token: token, in: scope)
    var damaged = exact
    let original = try XCTUnwrap(exact.sessionFact)
    damaged.sessionFact = .init(id: .init(), authoredAt: original.authoredAt,
                                heads: original.heads, payload: original.payload)

    XCTAssertThrowsError(try repository.acceptPhotoHistory(damaged, inputs: [photo])) {
      XCTAssertEqual($0 as? RecipeOrganizationHistoryError, .invalidEvidence)
    }
    XCTAssertTrue(try fixture.session().photos.isEmpty)
    XCTAssertNil(try repository.historyReceipt(for: token, in: scope))
    XCTAssertEqual(try store.load(), [batch])
    _ = try repository.acceptPhotoHistory(exact, inputs: [photo])
    XCTAssertEqual(try fixture.session().photos.map(\.id), [photo.photo.id])
    await history.close()
  }

  func testUnavailableLocalDeliveryLocationDoesNotProveAnEmptyQueue() throws {
    let fixture = try HistoryFixture()
    defer { fixture.removeFiles() }
    let url = try XCTUnwrap(URL(string: "unsupported-kitchenmemory-storage://queue/delivery"))
    let staging = SessionPhotoStagingStore(directory: url)
    XCTAssertThrowsError(try staging.load())
    XCTAssertThrowsError(try staging.reset())
    XCTAssertThrowsError(try RecipeOrganizationHistory.pendingSessionID(in: fixture.scope, historyURL: url))
  }
}
