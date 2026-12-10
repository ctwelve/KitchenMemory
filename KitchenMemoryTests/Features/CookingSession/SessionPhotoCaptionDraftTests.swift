// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class SessionPhotoCaptionDraftTests: XCTestCase {
  func testEarlierCompletionCannotSettleALaterSaveOfTheSameText() throws {
    let session = CookingSession.ID()
    let photo = SessionPhoto(id: .init(), digest: Data(repeating: 1, count: 32))
    let captions = SessionPhotoCaptionDrafts()
    captions.update("Saved", photo: photo, sessionID: session)
    let earlier = try XCTUnwrap(captions.beginSave("Saved", photoID: photo.id, sessionID: session))
    captions.discard(photo.id, sessionID: session)
    captions.update("Saved", photo: photo, sessionID: session)
    let later = try XCTUnwrap(captions.beginSave("Saved", photoID: photo.id, sessionID: session))

    captions.completeSave(earlier, photoID: photo.id, sessionID: session, accepted: true)
    XCTAssertEqual(captions.text(for: photo.id, sessionID: session), "Saved")

    captions.update("", photo: photo, sessionID: session)
    captions.completeSave(later, photoID: photo.id, sessionID: session, accepted: true)
    XCTAssertEqual(captions.text(for: photo.id, sessionID: session), "")
    XCTAssertEqual(captions.edit(for: photo.id, sessionID: session)?.observedCaption, "Saved")
  }

  func testFinishRequiresExplicitResolutionAndAnEarlierSaveKeepsNewerTyping() throws {
    let session = CookingSession.ID()
    let photo = SessionPhoto(id: .init(), digest: Data(repeating: 1, count: 32), caption: "Accepted caption")
    let captions = SessionPhotoCaptionDrafts()
    captions.update("First edit", photo: photo, sessionID: session)
    XCTAssertFalse(captions.permitsFinish(session))
    XCTAssertEqual(photo.caption, "Accepted caption")

    let saveID = try XCTUnwrap(captions.beginSave("First edit", photoID: photo.id, sessionID: session))
    captions.update("A newer edit", photo: photo, sessionID: session)
    captions.completeSave(saveID, photoID: photo.id, sessionID: session, accepted: true)
    XCTAssertEqual(captions.text(for: photo.id, sessionID: session), "A newer edit")
    XCTAssertFalse(captions.permitsFinish(session))

    captions.discard(photo.id, sessionID: session)
    XCTAssertTrue(captions.permitsFinish(session))
    XCTAssertNil(captions.text(for: photo.id, sessionID: session))
  }

  func testReturningToTheOldCaptionDuringSaveKeepsTheNewerDraft() throws {
    let session = CookingSession.ID()
    let photo = SessionPhoto(id: .init(), digest: Data(repeating: 1, count: 32))
    let captions = SessionPhotoCaptionDrafts()
    captions.update("First caption", photo: photo, sessionID: session)
    let saveID = try XCTUnwrap(captions.beginSave("First caption", photoID: photo.id, sessionID: session))

    captions.update("", photo: photo, sessionID: session)
    captions.completeSave(saveID, photoID: photo.id, sessionID: session, accepted: true)

    let edit = captions.edit(for: photo.id, sessionID: session)
    XCTAssertEqual(edit?.text, "")
    XCTAssertEqual(edit?.observedCaption, "First caption")
    XCTAssertFalse(captions.permitsFinish(session))
  }
}
