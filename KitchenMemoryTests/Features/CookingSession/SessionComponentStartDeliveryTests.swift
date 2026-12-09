// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class SessionComponentStartDeliveryTests: XCTestCase {
  func testDurableStartOutboxRetainsOccurrenceChoicesAndOriginalIdentity() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: "KitchenMemory.ComponentStart").defaults
    let parent = RecipeComponentLink.ID()
    let left = RecipeComponentLink.ID()
    let right = RecipeComponentLink.ID()
    let command = PendingCookingSessionCommand.start(
      sessionID: .init(), recipeID: .init(), revisionID: .init(), startedAt: Date(timeIntervalSince1970: 1_000),
      workingRatios: [
        .init(path: [parent, left], multiplier: .init(numerator: 3, denominator: 2)),
        .init(path: [parent, right], multiplier: .init(numerator: 2)),
      ]
    )
    DefaultsCookingSessionPresentationStore(defaults: defaults).pendingCommands = [command]
    let restored = DefaultsCookingSessionPresentationStore(defaults: defaults).pendingCommands
    XCTAssertEqual(restored, [command])
  }
}
