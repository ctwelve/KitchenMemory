// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class ExternalStoreProjectionRefreshTests: XCTestCase {
  func testRemoteNotificationRefreshesSmartFoldersWithoutALocalHistoryReceipt() async throws {
    let plan = AppLaunchPlan(store: .inMemory, sampleFixture: .empty,
      cloudSyncIsEnabledAtLaunch: false, offersCloudSyncSetting: false,
      initializesCloudKitSchema: false, simulatesStartupFailure: false, simulatesStartupDelay: false)
    let core = try PreparedCore(plan: plan, ownerID: .init(rawValue: "refresh-fixture"),
      preferences: VolatileKitchenPreferencesStore(), samples: BundledSampleRecipeProvider(),
      initialKitchenWasCreatedOverride: nil)
    let sessions = CookingSessionPresentationModel(sessions: core.cookingSessions,
      store: VolatileCookingSessionPresentationStore())
    var notificationPlan = plan
    notificationPlan.store = .personalCloud(containerIdentifier: "iCloud.refresh-fixture")
    let center = NotificationCenter()
    let refresh = AppStoreRefresh(core: core, sessionModel: sessions)
    let refreshed = expectation(description: "Production observer refreshed the graph")
    let observer = try XCTUnwrap(makePersistentStoreChangeObserver(plan: notificationPlan,
      refresh: refresh, notificationCenter: center, afterRefresh: { refreshed.fulfill() }))
    let writer = SmartFolders(kitchenID: core.kitchenID,
      repository: SwiftDataSmartFolderRepository(modelContainer: core.modelContainer))
    let id = SmartFolder.ID()
    let definition = try SmartFolderDefinition(name: "Dinner", query: SmartFolderQuery(locale: .current))
    try writer.perform(.create(id, definition))
    XCTAssertTrue(core.smartFolders.folders.isEmpty)

    center.post(name: .NSPersistentStoreRemoteChange, object: nil)
    await fulfillment(of: [refreshed], timeout: 2)

    XCTAssertEqual(core.smartFolders.folders.first?.id, id)
    XCTAssertEqual(core.smartFolders.folders.first?.definition, definition)
    XCTAssertEqual(refresh.revision, 1)
    withExtendedLifetime(observer) {}
  }
}
