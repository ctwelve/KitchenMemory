// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CloudKit
import Foundation
import KitchenKit
@testable import KitchenMemory
import UndoKit
import XCTest

@MainActor
final class KitchenOwnerCompositionTests: XCTestCase {
  func testMatchingOwnerWakesOnlyTheLiveScenesDispatchedHistory() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "HistoryOwnerRecovery").defaults
    let firstOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:first")
    let otherOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:other")
    var observed: Result<KitchenOwner.ID, Error> = .success(firstOwner)
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.owner-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { try observed.get() }
    )
    let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: identity))
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let recipe = try app.libraryModel.library.create(from: RecipeDraft(title: "Soup"))
    let organization = SwiftDataRecipeOrganizationRepository(modelContainer: app.modelContainer)
    let folder = Folder.ID()
    try organization.accept(organization.load(in: kitchen.id).prepare(
      folder: .create(id: folder, name: "Meals", parentID: nil)))
    let active = app.organizationHistory.presentation(for: UUID())
    let retired = app.organizationHistory.presentation(for: UUID())
    await active.open()
    await retired.open()
    let activeConfiguration = try XCTUnwrap(active.history.session?.configuration)
    let retiredConfiguration = try XCTUnwrap(retired.history.session?.configuration)

    observed = .success(otherOwner)
    await app.storeRefresh.revalidateOwner()
    await app.organizationHistory.waitForReconciliation()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    let activeFinished = expectation(description: "Matching proof wakes the live scene")
    let retiredFinished = expectation(description: "Actual disposal cancels the other scene's wait")
    var activeResult: HistorySubmissionResult?
    var retiredResult: HistorySubmissionResult?
    let activeMove = Task {
      defer { activeFinished.fulfill() }
      do { activeResult = try await active.history.move([recipe.id], to: folder) }
      catch { XCTFail("The live scene lost its move: \(error)") }
    }
    let retiredMove = Task {
      defer { retiredFinished.fulfill() }
      do { retiredResult = try await retired.history.move([recipe.id], to: folder) }
      catch { XCTFail("The retired move did not settle: \(error)") }
    }
    defer { activeMove.cancel(); retiredMove.cancel() }

    let activeDispatched = try await waitForPendingDelivery(in: activeConfiguration)
    let retiredDispatched = try await waitForPendingDelivery(in: retiredConfiguration)
    XCTAssertTrue(activeDispatched, "The live move must reach durable engine delivery")
    XCTAssertTrue(retiredDispatched, "The retired move must reach durable engine delivery before disposal")
    retired.disposeScene()
    await fulfillment(of: [retiredFinished], timeout: 2)
    XCTAssertEqual(retiredResult, .rejected)
    XCTAssertNil(try organization.load(in: kitchen.id).folders.primaryFolder(for: recipe.id))

    observed = .failure(CocoaError(.fileReadUnknown))
    await app.storeRefresh.revalidateOwner()
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    XCTAssertNil(activeResult)
    XCTAssertNil(try organization.load(in: kitchen.id).folders.primaryFolder(for: recipe.id))

    observed = .success(firstOwner)
    await app.storeRefresh.revalidateOwner()
    await fulfillment(of: [activeFinished], timeout: 2)
    if case .accepted? = activeResult {} else { XCTFail("The live move did not resume with matching proof") }
    XCTAssertEqual(try organization.load(in: kitchen.id).folders.primaryFolder(for: recipe.id), folder)
    if activeResult != nil { await active.disconnect() }
    if retiredResult != nil { await app.organizationHistory.waitForRetiredDraftMediaCleanup() }
  }

  private func waitForPendingDelivery(in configuration: HistorySessionConfiguration) async throws -> Bool {
    let deadline = ContinuousClock.now + .seconds(5)
    while ContinuousClock.now < deadline {
      do {
        let reader = try await HistoryStore.open(
          at: configuration.historyURL, workingIdentity: configuration.workingIdentity,
          mode: .existing, access: .readOnly, limits: configuration.limits
        )
        let inspection = Result { try reader.inspectScope(configuration.scope) }
        try await reader.close()
        if try inspection.get().pendingRecoveryCount == 1 { return true }
      } catch let failure as HistoryFailure where failure.cause == .busy {
        // The writer may have advanced while the inspection copy was being captured.
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    return false
  }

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

  func testCancelledStartupPersistsDifferentOwnerAndSignOutAcrossOfflineRelaunch() async throws {
    let ownerA = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a")
    let ownerB = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-b")
    let rejections: [Result<KitchenOwner.ID, Error>] = [.success(ownerB), .failure(CKError(.notAuthenticated))]
    for rejection in rejections {
      let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
      defer { try? FileManager.default.removeItem(at: directory) }
      let preferences = try makeTestUserDefaults(suiteNamePrefix: "CancelledOwnerRejection").defaults
      func resolve(_ ownerID: @escaping @MainActor () async throws -> KitchenOwner.ID) async throws -> KitchenOwnerIdentity {
        try await KitchenOwnerIdentity.resolveCloudOwner(
          containerIdentifier: "iCloud.owner-tests", preferences: preferences,
          eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: ownerID
        )
      }

      _ = try await resolve { ownerA }
      let attempt = Task {
        _ = try await resolve {
          withUnsafeCurrentTask { $0?.cancel() }
          return try rejection.get()
        }
      }
      do {
        try await attempt.value
        XCTFail("A cancelled startup attempt must abandon its result.")
      } catch is CancellationError {}

      let offline = try await resolve { throw CocoaError(.fileReadUnknown) }
      let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: offline))
      XCTAssertEqual(app.ownerID, ownerA)
      XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
    }
  }

  func testCancelledMatchingOwnerDoesNotRestoreOfflineAdmission() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "CancelledOwnerConfirmation").defaults
    let ownerA = KitchenOwner.ID(rawValue: "cloudkit:iCloud.owner-tests:owner-a")
    func resolve(_ ownerID: @escaping @MainActor () async throws -> KitchenOwner.ID) async throws -> KitchenOwnerIdentity {
      try await KitchenOwnerIdentity.resolveCloudOwner(
        containerIdentifier: "iCloud.owner-tests", preferences: preferences,
        eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: ownerID
      )
    }

    _ = try await resolve { ownerA }
    let signedOut = try await resolve { throw CKError(.notAuthenticated) }
    XCTAssertEqual(signedOut.cloudAuthority?.verificationAtLaunch, .rejected)

    let attempt = Task {
      _ = try await resolve {
        withUnsafeCurrentTask { $0?.cancel() }
        return ownerA
      }
    }
    do {
      try await attempt.value
      XCTFail("A cancelled startup attempt must abandon its result.")
    } catch is CancellationError {}

    let offline = try await resolve { throw CocoaError(.fileReadUnknown) }
    let app = try AppRuntime.testing(.init(library: .empty, kitchenOwner: offline))
    XCTAssertFalse(app.storeRefresh.nativeOwnerIsAdmitted)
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
