// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import XCTest

@MainActor
final class SessionPhotoStagingBoundaryTests: XCTestCase {
  func testInvalidBatchAndTransitionNeverReplacePendingBytes() throws {
    let directory = makeStagingDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = SessionPhotoStagingStore(directory: directory)
    let photos = try photoInputs()
    let sessionID = CookingSession.ID()
    let time = Date()
    let batch = try store.stage([photos.first], sessionID: sessionID, failedSelections: 1, at: time)
    let invalidBatches: [([SessionPhotoInput], Int)] = [
      ([], 1), ([photos.second], -1), ([photos.second, photos.second], 0), ([photos.first], 0),
    ]
    for (inputs, failed) in invalidBatches {
      XCTAssertThrowsError(try store.stage(inputs, sessionID: sessionID, failedSelections: failed, at: time))
    }
    XCTAssertThrowsError(try store.detach(batch.id))
    XCTAssertThrowsError(try store.edit(batch.id, photoID: photos.second.photo.id, caption: nil, target: nil))
    try store.approve(batch.id)
    XCTAssertThrowsError(try store.approve(batch.id))
    XCTAssertThrowsError(try store.edit(batch.id, photoID: photos.first.photo.id, caption: "Ignored", target: nil))
    try store.remove(UUID())
    let retained = try XCTUnwrap(store.load().first)
    XCTAssertEqual(retained.intention, batch.intention)
    XCTAssertEqual(retained.phase, .approved)
    XCTAssertEqual(try store.inputs(for: retained), [photos.first])
  }

  func testCorruptManifestIsPreservedInsteadOfReplacedWithAnEmptyQueue() throws {
    let directory = makeStagingDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = SessionPhotoStagingStore(directory: directory)
    let session = CookingSession.ID()
    let photos = try photoInputs()
    let batch = try store.stage([photos.first], sessionID: session, failedSelections: 0, at: Date())
    let invalid = [Manifest(version: 99, batches: [batch]), Manifest(version: 1, batches: [batch, batch])]
    let url = directory.appendingPathComponent("PhotoBatches.json")
    for manifest in invalid {
      let corrupt = try JSONEncoder().encode(manifest)
      try corrupt.write(to: url, options: .atomic)
      XCTAssertThrowsError(try store.load()) { error in
        XCTAssertEqual((error as? CocoaError)?.code, .fileReadCorruptFile)
      }
      XCTAssertThrowsError(try store.stage([photos.second], sessionID: session, failedSelections: 0, at: Date()))
      XCTAssertEqual(try Data(contentsOf: url), corrupt)
      XCTAssertEqual(try store.bytes(for: photos.first.photo), photos.first.jpeg)
    }
    try store.reset()
    try store.reset()
    XCTAssertTrue(try store.load().isEmpty)
    XCTAssertThrowsError(try store.bytes(for: photos.first.photo))
  }

  func testTransferWithOneUnmappedTargetRetainsWholeBatchAndBothPayloads() throws {
    let fixture = try ProgressHistoryFixture()
    defer { fixture.base.removeFiles() }
    let store = SessionPhotoStagingStore(directory: fixture.base.directory.appendingPathComponent("Pending"))
    let jpeg = try makeSessionPhotoJPEGFixture()
    let mapped = try SessionPhotoInput(jpeg: jpeg, caption: "Mapped", target: fixture.completed.target)
    let unmapped = try SessionPhotoInput(jpeg: jpeg, caption: "No matching step", target: .instruction(.init()))
    let batch = try store.stage([mapped, unmapped], sessionID: fixture.id, failedSelections: 0, at: Date())
    _ = try fixture.sessions.perform(.finish(.init(closureID: .init(), sessionID: fixture.id,
      finishedAt: Date(), hasMeaningfulDraft: false)))
    let continuation = CookingSession.ID()
    let result = try fixture.sessions.perform(.continueSession(.init(sessionID: continuation,
      sourceSessionID: fixture.id, startedAt: Date())))
    guard case let .accepted(destination) = result else {
      XCTFail("Expected a Continuation with the original step mapping")
      return
    }
    XCTAssertThrowsError(try store.transfer(batch.id, into: destination, at: Date()))
    XCTAssertEqual(try store.load(), [batch])
    XCTAssertEqual(try store.inputs(for: batch), [mapped, unmapped])
    XCTAssertTrue(destination.photos.isEmpty)
  }

  func testDraftCannotStageAnInputWhoseMetadataDigestDoesNotMatchItsPixels() throws {
    let directory = makeStagingDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = SessionPhotoStagingStore(directory: directory)
    let input = try photoInputs().first
    let object = try JSONEncoder().encode(CorruptInput(
      photo: .init(id: input.photo.id, digest: Data(repeating: 0, count: 32)), jpeg: input.jpeg))
    let retained = try JSONDecoder().decode(SessionPhotoInput.self, from: object)
    XCTAssertThrowsError(try store.stage([retained], sessionID: .init(), failedSelections: 0, at: Date()))
    XCTAssertTrue(try store.load().isEmpty)
    XCTAssertThrowsError(try store.bytes(for: input.photo))
  }

  private struct Manifest: Encodable {
    let version: Int
    let batches: [StagedSessionPhotoBatch]
  }

  private struct CorruptInput: Encodable {
    let photo: SessionPhoto
    let jpeg: Data
  }

  private func makeStagingDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  private func photoInputs() throws -> (first: SessionPhotoInput, second: SessionPhotoInput) {
    let jpeg = try makeSessionPhotoJPEGFixture()
    return (try SessionPhotoInput(jpeg: jpeg), try SessionPhotoInput(jpeg: jpeg, caption: "Exact"))
  }
}
