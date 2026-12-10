// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

extension OrganizationHistoryPresentation {
  func applyPlanning(_ command: PlannedCookHistoryCommand) async -> Bool {
    await submitHistoryChange { try await history.plan(command) }
  }
}

func planningHistoryActionName(_ payload: HistoryPayload, locale: Locale) -> String? {
  guard payload.family == PlannedCookHistoryPresentation.family, payload.version == 1,
        let metadata = try? JSONDecoder().decode(PlannedCookHistoryPresentation.self, from: payload.data)
  else { return nil }
  return planningHistoryNames[metadata.action]?.localized(for: locale)
}

private let planningHistoryNames: [PlannedCookHistoryAction: LocalizedStringResource] = [
  .create: .planningHistoryCreate,
  .planAgain: .planningHistoryPlanAgain,
  .requirements: .planningHistoryRequirements,
  .readiness: .planningHistoryReadiness,
  .alternative: .ingredientChoiceHistory,
  .purchase: .planningHistoryPurchase,
  .correction: .planningHistoryCorrection,
  .date: .planningHistoryDate,
  .cancel: .planningHistoryCancel,
  .delete: .planningHistoryDelete,
]
