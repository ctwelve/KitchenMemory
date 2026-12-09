// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

extension SwiftDataRecipeOrganizationRepository {
  func requireHistoryRecipe(
    _ recipeID: Recipe.ID, scope: RecipeOrganizationHistoryScope, context: ModelContext, allowHidden: Bool = false
  ) throws {
    let authority = try SwiftDataRecipeRepository(context: context).recipeAuthority(id: recipeID)
    if case let .available(value) = authority, value.recipe.kitchenID == scope.kitchenID { return }
    if allowHidden, case let .deleted(value) = authority, value.recipe.kitchenID == scope.kitchenID { return }
    throw RecipeOrganizationHistoryError.ineligible
  }

  func validateHistoryScope(_ scope: RecipeOrganizationHistoryScope, context: ModelContext) throws {
    guard !scope.storeID.isEmpty, !scope.ownerID.rawValue.isEmpty,
          let kitchen = try KitchenRecordStore(context: context).kitchen(id: scope.kitchenID),
          kitchen.ownerID == nil || kitchen.ownerID == scope.ownerID else {
      throw RecipeOrganizationHistoryError.invalidScope
    }
  }
}
