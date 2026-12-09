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
