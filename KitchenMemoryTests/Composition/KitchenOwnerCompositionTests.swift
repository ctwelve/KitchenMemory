// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class KitchenOwnerCompositionTests: XCTestCase {
  func testKnownCloudOwnerRejectionSurvivesOfflineRelaunch() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "KitchenOwnerCompositionTests").defaults
    let ownerA = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a")
    let ownerB = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-b")
    var lookup: Result<KitchenOwner.ID, Error> = .success(ownerA)

    func launch(index: OwnerSpotlightProbe? = nil) async throws -> PreparedApp {
      let owner = try await KitchenOwnerIdentity.resolveCloudOwner(
        containerIdentifier: "iCloud.owner-tests", preferences: preferences,
        eligibilityStore: CloudOwnerEligibilityStore(directory: directory),
        ownerID: { try lookup.get() }
      )
      let app = try AppRuntime.testing(.init(library: .empty, recipeSpotlightIndex: index, kitchenOwner: owner))
      _ = try app.libraryModel.library.create(from: RecipeDraft(title: "Private Soup"))
      app.reloadAfterExternalStoreChange()
      await app.recipeSpotlight?.finishPendingUpdates()
      return app
    }

    let criteria = RecipeFindCriteria(text: "soup")
    let firstIndex = OwnerSpotlightProbe()
    let first = try await launch(index: firstIndex)
    XCTAssertTrue(first.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertEqual(try first.recipeIntegrations.find(criteria).map(\.revision.title), ["Private Soup"])
    XCTAssertEqual(firstIndex.entries.values.map(\.title), ["Private Soup"])

    lookup = .failure(CocoaError(.fileReadUnknown))
    let ordinaryOffline = try await launch()
    XCTAssertTrue(ordinaryOffline.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertEqual(try ordinaryOffline.recipeIntegrations.find(criteria).map(\.revision.title), ["Private Soup"])

    lookup = .success(ownerB)
    await first.storeRefresh.revalidateOwner()
    await first.recipeSpotlight?.finishPendingUpdates()
    XCTAssertFalse(first.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertTrue(firstIndex.entries.isEmpty)
    XCTAssertFalse(first.storeRefresh.perform())
    let rejectedRevision = first.storeRefresh.revision
    await first.recordsMaintenance.performOpportunity()
    XCTAssertEqual(first.storeRefresh.revision, rejectedRevision)

    lookup = .failure(CocoaError(.fileReadUnknown))
    let rejectedIndex = OwnerSpotlightProbe()
    let rejectedOffline = try await launch(index: rejectedIndex)
    XCTAssertEqual(rejectedOffline.ownerID, ownerA)
    XCTAssertFalse(rejectedOffline.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertFalse(rejectedOffline.storeRefresh.perform())
    XCTAssertThrowsError(try rejectedOffline.recipeIntegrations.find(criteria)) {
      XCTAssertEqual($0 as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertTrue(rejectedIndex.entries.isEmpty)

    lookup = .success(ownerA)
    await first.storeRefresh.revalidateOwner()
    await first.recipeSpotlight?.finishPendingUpdates()
    XCTAssertTrue(first.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertEqual(firstIndex.entries.values.map(\.title), ["Private Soup"])

    let restoredIndex = OwnerSpotlightProbe()
    let restored = try await launch(index: restoredIndex)
    XCTAssertEqual(try restored.recipeIntegrations.find(criteria).map(\.revision.title), ["Private Soup"])
    XCTAssertEqual(restoredIndex.entries.values.map(\.title), ["Private Soup"])

    lookup = .failure(CocoaError(.fileReadUnknown))
    let restoredOffline = try await launch()
    XCTAssertEqual(try restoredOffline.recipeIntegrations.find(criteria).map(\.revision.title), ["Private Soup"])
  }

  func testUnwritableOwnerEligibilityLeavesTheLibraryClosedAndPreservesTheFile() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .notDirectory)
    let blocker = Data("Existing file".utf8)
    try blocker.write(to: directory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "KitchenOwnerEligibilityFailure").defaults
    let owner = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory),
      ownerID: { KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a") }
    )
    let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: owner))
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertFalse(app.storeRefresh.perform())
    XCTAssertEqual(try Data(contentsOf: directory), blocker)
  }

  func testExplicitStoreOwnerConflictRequiresMatchingCloudProofBeforeReopening() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "StoreOwnerConflict").defaults
    let ownerA = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a")
    var lookup: Result<KitchenOwner.ID, Error> = .success(ownerA)
    let owner = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory),
      ownerID: { try lookup.get() }
    )
    let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: owner))
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let other = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "owner-b"), name: kitchen.name)
    try app.recipeRepository.save(other)
    XCTAssertFalse(app.storeRefresh.perform())
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)

    try app.recipeRepository.save(kitchen)
    lookup = .failure(CocoaError(.fileReadUnknown))
    await app.storeRefresh.revalidateOwner()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertFalse(app.storeRefresh.perform())

    lookup = .success(ownerA)
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertTrue(app.storeRefresh.perform())
  }

  func testReadOnlyEligibilityDirectoryRevokesOfflineFallbackAcrossRelaunch() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let manager = FileManager.default
    defer {
      try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
      try? manager.removeItem(at: directory)
    }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "OwnerEligibilityRevocation").defaults
    let ownerA = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a")
    let ownerB = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-b")
    var lookup: Result<KitchenOwner.ID, Error> = .success(ownerA)
    func resolve() async throws -> KitchenOwnerIdentity {
      try await KitchenOwnerIdentity.resolveCloudOwner(
        containerIdentifier: "iCloud.owner-tests", preferences: preferences,
        eligibilityStore: CloudOwnerEligibilityStore(directory: directory),
        ownerID: { try lookup.get() }
      )
    }
    let owner = try await resolve()
    let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: owner))
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
    try XCTSkipIf(manager.isWritableFile(atPath: directory.path), "The test host can write to read-only directories.")

    lookup = .success(ownerB)
    await app.storeRefresh.revalidateOwner()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)

    lookup = .failure(CocoaError(.fileReadUnknown))
    do {
      _ = try await resolve()
      XCTFail("A relaunch must lose its cached fallback when the stale receipt cannot be replaced.")
    } catch let error as CocoaError {
      XCTAssertEqual(error.code, .fileReadUnknown)
    }

    try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    lookup = .success(ownerA)
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    lookup = .failure(CocoaError(.fileReadUnknown))
    let recovered = try await resolve()
    XCTAssertEqual(recovered.cloudAuthority?.verificationAtLaunch, .unverified)
  }
}

@MainActor
private final class OwnerSpotlightProbe: RecipeSpotlightIndexing {
  private(set) var entries: [String: RecipeSpotlightEntry] = [:]

  func clear() async throws { entries.removeAll() }
  func remove(_ ids: [String]) async throws {
    for id in ids { entries.removeValue(forKey: id) }
  }
  func upsert(_ entries: [RecipeSpotlightEntry]) async throws {
    for entry in entries { self.entries[entry.id] = entry }
  }
}
