// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

@MainActor
struct RecipeSessionObservationEnvironment {
  let sessions: CookingSessions
  let library: RecipeLibraryModel
}

extension EnvironmentValues {
  @Entry var recipeSessionObservations: RecipeSessionObservationEnvironment?
}
