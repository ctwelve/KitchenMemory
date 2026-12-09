// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalCookingWorkScopeTests: XCTestCase {
  func testOwnerStoreAndKitchenIsolateLocalTimerFilesAcrossReopenAndReset() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let owner = KitchenOwner.ID(rawValue: "test-owner")
    let kitchen = Kitchen.ID()
    let session = UUID()
    let primary = LocalCookingWorkScope(ownerID: owner, storeID: "local", kitchenID: kitchen, baseURL: directory)
    let otherScopes = [
      LocalCookingWorkScope(ownerID: .init(rawValue: "other-owner"), storeID: "local",
        kitchenID: kitchen, baseURL: directory),
      LocalCookingWorkScope(ownerID: owner, storeID: "other-store", kitchenID: kitchen, baseURL: directory),
      LocalCookingWorkScope(ownerID: owner, storeID: "local", kitchenID: .init(), baseURL: directory),
    ]
    let allScopes = [primary] + otherScopes
    XCTAssertEqual(Set(allScopes.map(\.photoDirectory)).count, allScopes.count)
    XCTAssertEqual(Set(allScopes.map(\.plannedStartFile)).count, allScopes.count)
    XCTAssertEqual(Set(allScopes.map(\.notificationNamespace)).count, allScopes.count)

    let legacyFile = directory.appending(path: "CookingTimers", directoryHint: .isDirectory)
      .appending(path: "Current.json", directoryHint: .notDirectory)
    let legacy = openTimers(at: legacyFile)
    let legacyID = try XCTUnwrap(legacy.start(name: "Previous timer", duration: 60, sessionID: session,
      instructionID: nil))
    let timers = openTimers(at: primary.timerFile)
    XCTAssertTrue(timers.timers.isEmpty)
    let timerID = try XCTUnwrap(timers.start(name: "Private timer", duration: 60, sessionID: session,
      instructionID: nil))

    var otherIDs: [UUID] = []
    for scope in otherScopes {
      let separate = openTimers(at: scope.timerFile)
      XCTAssertTrue(separate.timers.isEmpty)
      otherIDs.append(try XCTUnwrap(separate.start(name: "Separate timer", duration: 60, sessionID: session,
        instructionID: nil)))
    }
    let reopenedScope = LocalCookingWorkScope(ownerID: owner, storeID: "local", kitchenID: kitchen, baseURL: directory)
    XCTAssertEqual(reopenedScope.notificationNamespace, primary.notificationNamespace)
    let reopened = openTimers(at: reopenedScope.timerFile)
    XCTAssertEqual(reopened.timers.map(\.id), [timerID])
    XCTAssertTrue(reopened.clear())
    XCTAssertTrue(openTimers(at: primary.timerFile).timers.isEmpty)
    XCTAssertEqual(openTimers(at: legacyFile).timers.map(\.id), [legacyID])
    for (scope, expectedID) in zip(otherScopes, otherIDs) {
      XCTAssertEqual(openTimers(at: scope.timerFile).timers.map(\.id), [expectedID])
    }
  }

  private func openTimers(at file: URL) -> CookingTimers {
    CookingTimers(store: CookingTimerFileStore(file: file), alerts: InertCookingTimerAlerts())
  }
}
