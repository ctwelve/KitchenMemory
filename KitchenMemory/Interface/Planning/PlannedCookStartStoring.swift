// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// The local Start identity and choices, persisted before attempting the shared transaction.
struct PlannedCookStartIntention: Codable, Equatable {
  let sessionID: CookingSession.ID
  let operationID: PlannedCookOperation.ID
  let startedAt: Date
  let selection: PlannedCookStartSelection
  var workingRatios: [RecipeComponentWorkingRatio]?

  init(selection: PlannedCookStartSelection) {
    sessionID = .init()
    operationID = .init()
    startedAt = Date()
    self.selection = selection
  }
}

/// Storage for one app graph's pending Planned Starts.
@MainActor
protocol PlannedCookStartStoring {
  func load() throws -> [PlannedCook.ID: PlannedCookStartIntention]
  func save(_ pending: [PlannedCook.ID: PlannedCookStartIntention]) throws
  func clear() throws
}
