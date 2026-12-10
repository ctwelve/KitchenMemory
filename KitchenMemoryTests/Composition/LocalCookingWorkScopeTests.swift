// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenKit
import CoreData
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalCookingWorkScopeTests: XCTestCase {
  func testSyncTransportKeepsTheSameDurableWorkAndResetScope() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    // Inspect both launch configurations without opening the person's default library.
    let local = try KitchenMemorySchema.makeConfiguration(
      inMemory: false, storeURL: nil, synchronization: .localOnly)
    let cloud = try KitchenMemorySchema.makeConfiguration(
      inMemory: false, storeURL: nil, synchronization: .personalCloud(containerIdentifier: "iCloud.scope-regression"))
    let defaultURL = try XCTUnwrap(local.url)
    XCTAssertEqual(defaultURL, cloud.url, "Transport changes do not select a different library file")
    // Scope reads a durable store UUID. Relocate both descriptions and open only the local store.
    local.url = root.appending(path: defaultURL.lastPathComponent)
    cloud.url = root.appending(path: try XCTUnwrap(cloud.url).lastPathComponent)
    let container = try KitchenMemorySchema.loadContainer(description: local)
    let localURL = try XCTUnwrap(container.persistentStoreCoordinator.persistentStores.first?.url)
    let cloudURL = try XCTUnwrap(cloud.url)
    let owner = KitchenOwner.ID(rawValue: "test-owner")
    let kitchen = Kitchen.ID()
    let first = try LocalCookingWorkScope(ownerID: owner,
      storeID: LocalCookingWorkScope.storeIdentity(for: [cloudURL]), kitchenID: kitchen, baseURL: root)
    let second = try LocalCookingWorkScope(ownerID: owner,
      storeID: LocalCookingWorkScope.storeIdentity(for: [localURL]), kitchenID: kitchen, baseURL: root)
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
    XCTAssertNotEqual(try LocalCookingWorkScope.storeIdentity(for: [localURL]),
      try LocalCookingWorkScope.storeIdentity(
        for: another.persistentStoreCoordinator.persistentStores.compactMap(\.url)))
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
