// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

struct PlannedCookStartPrompt: Identifiable {
  let id = UUID()
  let requests: [RecipeComponentScaleRequest]
  fileprivate let planID: PlannedCook.ID
  fileprivate let intention: PlannedCookStartIntention
}

enum PlannedCookStartDeliveryError: Error {
  case stalePrompt
}

/// Owns the device-local retry record. PlannedCooks accepts the Session root and Plan link together.
@MainActor
final class PlannedCookStartDelivery {
  enum Result {
    case started(PlannedCook)
    case scales(PlannedCookStartPrompt)
  }

  private let service: PlannedCooks
  private let store: any PlannedCookStartStoring

  init(service: PlannedCooks, store: any PlannedCookStartStoring) {
    self.service = service
    self.store = store
  }

  func start(_ plan: PlannedCook) throws -> Result {
    var pending = try store.load()
    let intention = pending[plan.id] ?? PlannedCookStartIntention(selection: .init(plan: plan))
    if pending[plan.id] == nil {
      pending[plan.id] = intention
      try store.save(pending)
    }
    return try deliver(intention, for: plan.id, pending: pending)
  }

  func resume(_ prompt: PlannedCookStartPrompt, ratios: [RecipeComponentWorkingRatio]) throws -> Result {
    var pending = try store.load()
    guard var intention = pending[prompt.planID], intention == prompt.intention else {
      throw PlannedCookStartDeliveryError.stalePrompt
    }
    intention.workingRatios = RecipeComponentWorkingRatio.merging(intention.workingRatios, with: ratios)
    pending[prompt.planID] = intention
    try store.save(pending)
    return try deliver(intention, for: prompt.planID, pending: pending)
  }

  func reset() throws { try store.clear() }

  private func deliver(
    _ intention: PlannedCookStartIntention, for planID: PlannedCook.ID,
    pending: [PlannedCook.ID: PlannedCookStartIntention]
  ) throws -> Result {
    var remaining = pending
    remaining.removeValue(forKey: planID)
    do {
      let plan = try service.startCooking(
        planID, sessionID: intention.sessionID, operationID: intention.operationID, startedAt: intention.startedAt,
        componentWorkingRatios: intention.workingRatios, expectedSelection: intention.selection
      )
      try store.save(remaining)
      return .started(plan)
    } catch let RecipeComponentError.workingScalesRequired(requests) {
      return .scales(.init(requests: requests, planID: planID, intention: intention))
    } catch let error as RecipeComponentError {
      if !error.isMissingSessionStartContent { try store.save(remaining) }
      throw error
    } catch PlannedCookError.startSelectionChanged {
      try store.save(remaining)
      throw PlannedCookError.startSelectionChanged
    }
  }
}
