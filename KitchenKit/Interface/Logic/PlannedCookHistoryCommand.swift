// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import UndoKit

/// One deliberate planning action submitted to the initiating scene's shared history.
public enum PlannedCookHistoryCommand: Codable, Sendable {
  case create(PlannedCook.ID, PlannedCookSelection, PlannedCookDay?)
  case change(PlannedCook.ID, PlannedCookChange)
  case requirements(PlannedCook.ID, PlannedCookSelection)
  case planAgain(source: PlannedCook.ID, id: PlannedCook.ID)

  var planID: PlannedCook.ID {
    switch self {
    case let .create(id, _, _), let .change(id, _), let .requirements(id, _), let .planAgain(_, id): id
    }
  }

  var action: PlannedCookHistoryAction? {
    switch self {
    case .create: .create
    case .planAgain: .planAgain
    case .requirements: .requirements
    case let .change(_, change):
      switch change {
      case .readiness: .readiness
      case .chooseAlternative: .alternative
      case .purchase: .purchase
      case .correctPurchase: .correction
      case .date: .date
      case .cancel: .cancel
      case .delete: .delete
      case .restore, .acceptOverlappingPurchases: nil
      }
    }
  }
}

/// Native action labels. The application localizes these separately from the recorded operation.
public enum PlannedCookHistoryAction: String, Codable, Sendable {
  case create
  case planAgain
  case requirements
  case readiness
  case alternative
  case purchase
  case correction
  case date
  case cancel
  case delete
}

/// Presentation metadata for the shared native Undo timeline.
public struct PlannedCookHistoryPresentation: Codable, Sendable {
  public static let family = "kitchenmemory.planned-cook.action"
  public let action: PlannedCookHistoryAction
}

public extension RecipeOrganizationHistory {
  /// Changes when planning submission, compensation, or recovered delivery accepts domain evidence.
  var latestPlanningReceiptID: UUID? { planningHost?.latestReceiptID }

  /// Submits one atomic planning action. Starting or finishing a Session does not use this method.
  func plan(_ command: PlannedCookHistoryCommand) async throws -> HistorySubmissionResult {
    guard let session, let host, let planningOperation else { throw RecipeOrganizationHistoryError.notOpen }
    _ = try await invalidateInterference()
    guard host.pending == nil, !sessionDeliveryIsBlocked else { throw RecipeOrganizationHistoryError.ineligible }
    let request = PlannedCookHistoryRequest(id: UUID(), command: command, action: command.action)
    return await (try session.commands(for: planningOperation)).submit(request)
  }
}
