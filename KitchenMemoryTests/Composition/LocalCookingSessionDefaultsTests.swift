// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalCookingSessionDefaultsTests: XCTestCase {
  func testPrivatePresentationAndOutboxStayInTheirLocalWorkScope() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: "LocalCookingSessionDefaults").defaults
    let directory = FileManager.default.temporaryDirectory
    let kitchen = Kitchen.ID()
    let firstScope = LocalCookingWorkScope(ownerID: .init(rawValue: "first-owner"),
      storeID: "local", kitchenID: kitchen, baseURL: directory)
    let secondScope = LocalCookingWorkScope(ownerID: .init(rawValue: "second-owner"),
      storeID: "local", kitchenID: kitchen, baseURL: directory)
    let legacy = DefaultsCookingSessionPresentationStore(defaults: defaults)
    let first = DefaultsCookingSessionPresentationStore(defaults: defaults, namespace: firstScope.defaultsNamespace)
    let second = DefaultsCookingSessionPresentationStore(defaults: defaults, namespace: secondScope.defaultsNamespace)
    let legacyEvidence = Evidence(note: "Earlier private note")
    let firstEvidence = Evidence(note: "First private note")
    let secondEvidence = Evidence(note: "Second private note")

    store(legacyEvidence, in: legacy)
    assertEmpty(first)
    store(firstEvidence, in: first)
    assertEmpty(second)
    store(secondEvidence, in: second)
    let reopened = DefaultsCookingSessionPresentationStore(defaults: defaults, namespace: firstScope.defaultsNamespace)

    assertRetained(firstEvidence, in: reopened)
    reopened.clear()
    assertEmpty(first)
    assertRetained(secondEvidence, in: second)
    assertRetained(legacyEvidence, in: legacy)
  }

  @MainActor
  private struct Evidence {
    let draft: CookingSessionEntryDraft
    let pending: PendingCookingSessionCommand
    let waiting: PendingCookingSessionCommand
    let publication: CookingSessionHistoryPublication
    let visit: CookingSessionVisit
    let reading: CookingSessionReadingPreference

    init(note: String) {
      let id = CookingSession.ID()
      let date = Date(timeIntervalSince1970: 1_800_000_000)
      draft = CookingSessionEntryDraft(sessionID: id, text: note, target: nil)
      pending = .stop(factID: .init(), sessionID: id, authoredAt: date)
      waiting = .start(sessionID: .init(), recipeID: .init(), revisionID: .init(), startedAt: date)
      publication = .submission(.init(), draft)
      visit = CookingSessionVisit(sessionID: id, lastVisitedAt: date, dismissedStaleNudge: true)
      reading = CookingSessionReadingPreference(sessionID: id, keepsScreenAwake: false)
    }
  }

  private func store(_ evidence: Evidence, in store: DefaultsCookingSessionPresentationStore) {
    store.currentSessionID = evidence.draft.sessionID
    store.deliveryState = .init(pendingCommands: [evidence.pending], waitingComponentStarts: [evidence.waiting])
    store.pendingHistoryPublication = evidence.publication
    store.entryDrafts = [evidence.draft]
    store.sessionVisits = [evidence.visit]
    store.readingPreferences = [evidence.reading]
  }

  private func assertEmpty(_ store: DefaultsCookingSessionPresentationStore) {
    XCTAssertNil(store.currentSessionID)
    XCTAssertTrue(store.pendingCommands.isEmpty)
    XCTAssertTrue(store.deliveryState.waitingComponentStarts.isEmpty)
    XCTAssertNil(store.pendingHistoryPublication)
    XCTAssertTrue(store.entryDrafts.isEmpty)
    XCTAssertTrue(store.sessionVisits.isEmpty)
    XCTAssertTrue(store.readingPreferences.isEmpty)
  }

  private func assertRetained(_ evidence: Evidence, in store: DefaultsCookingSessionPresentationStore) {
    XCTAssertEqual(store.currentSessionID, evidence.draft.sessionID)
    XCTAssertEqual(store.pendingCommands, [evidence.pending])
    XCTAssertEqual(store.deliveryState.waitingComponentStarts, [evidence.waiting])
    XCTAssertEqual(store.pendingHistoryPublication, evidence.publication)
    XCTAssertEqual(store.entryDrafts, [evidence.draft])
    XCTAssertEqual(store.sessionVisits, [evidence.visit])
    XCTAssertEqual(store.readingPreferences, [evidence.reading])
  }
}
