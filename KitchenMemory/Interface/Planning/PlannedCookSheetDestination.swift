// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit

enum PlannedCookSheetDestination: Identifiable {
  case plans
  case shopping
  case recipe(StoredRecipe)
  case plan(PlannedCook.ID)

  var id: String {
    switch self {
    case .plans: "plans"
    case .shopping: "shopping"
    case let .recipe(recipe): "plan-\(recipe.id.rawValue)"
    case let .plan(id): "plan-details-\(id.rawValue)"
    }
  }
}
