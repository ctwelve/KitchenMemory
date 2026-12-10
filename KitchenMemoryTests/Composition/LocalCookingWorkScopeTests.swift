// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import CoreData
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalCookingWorkScopeTests: XCTestCase {
  func testURLAndContainerKeepTheSameDurableWorkAndResetScope() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    // The package tests check that changing transport preserves the store URL.
    // Exercise both host identifiers against the same disposable durable store.
    let url = root.appending(path: "KitchenMemory.sqlite")
    let container = try KitchenMemorySchema.makeContainer(storeURL: url)
    let owner = KitchenOwner.ID(rawValue: "test-owner")
    let kitchen = Kitchen.ID()
    let first = try LocalCookingWorkScope(ownerID: owner,
      storeID: LocalCookingWorkScope.storeIdentity(for: [url]), kitchenID: kitchen, baseURL: root)
    let second = try LocalCookingWorkScope(ownerID: owner,
      storeID: LocalCookingWorkScope.storeIdentity(for: container, inMemory: false), kitchenID: kitchen, baseURL: root)
    XCTAssertEqual(first.photoDirectory, second.photoDirectory)
    XCTAssertEqual(first.plannedStartFile, second.plannedStartFile)
    XCTAssertEqual(first.defaultsNamespace, second.defaultsNamespace)
    XCTAssertEqual(first.notificationNamespace, second.notificationNamespace)
    let timers = openTimers(at: first.timerFile)
    let id = try XCTUnwrap(timers.start(name: "Soup", duration: 60, sessionID: UUID(), instructionID: nil))
    let reopened = openTimers(at: second.timerFile)
    XCTAssertEqual(reopened.timers.map(\.id), [id])
    try reopened.resetForKitchenReset()
    XCTAssertTrue(openTimers(at: first.timerFile).timers.isEmpty)
    let another = try KitchenMemorySchema.makeContainer(inMemory: false,
      storeURL: root.appending(path: "Other.store"))
    XCTAssertNotEqual(try LocalCookingWorkScope.storeIdentity(for: container, inMemory: false),
      try LocalCookingWorkScope.storeIdentity(for: another, inMemory: false))
  }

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
