// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import UndoKit
import XCTest

@MainActor
final class RecipeDraftPhotoDeliveryTests: XCTestCase {
  func testDisposingOneWindowReclaimsOnlyItsHistoryCopies() async throws {
    let app = try AppRuntime.testing()
    let draft = try XCTUnwrap(app.libraryModel.drafts.begin())
    let first = app.organizationHistory.presentation(for: UUID())
    let second = app.organizationHistory.presentation(for: UUID())
    first.updateLocale(Locale(identifier: "en_US"))
    second.updateLocale(Locale(identifier: "en_US"))
    let bytes = Data([41, 43, 47])
    guard case .accepted = await first.editDraftPhoto(draft.id, command: .replaceHero(bytes)),
          case .accepted = await second.editDraftPhoto(draft.id, command: .addGallery([bytes])) else {
      XCTFail("Each window must accept its own photo action")
      return
    }
    let firstObjects = try XCTUnwrap(first.history.session?.documentURL).deletingLastPathComponent()
      .appendingPathComponent("DraftMedia")
    let secondObjects = try XCTUnwrap(second.history.session?.documentURL).deletingLastPathComponent()
      .appendingPathComponent("DraftMedia")
    XCTAssertTrue(FileManager.default.fileExists(atPath: firstObjects.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: secondObjects.path))
    XCTAssertEqual(first.nativeUndoManager?.undoActionName, "Add Hero Photo")
    XCTAssertEqual(second.nativeUndoManager?.undoActionName, "Add Gallery Photos")
    first.disposeScene()
    await app.organizationHistory.waitForRetiredDraftMediaCleanup()
    XCTAssertFalse(FileManager.default.fileExists(atPath: firstObjects.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: secondObjects.path))
    XCTAssertEqual(draft.session.media?.compactMap(\.imageData), [bytes, bytes])
    await second.undo()
    XCTAssertEqual(draft.session.media?.compactMap(\.imageData), [bytes])
  }
}
