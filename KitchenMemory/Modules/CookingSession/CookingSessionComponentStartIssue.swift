// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

extension RecipeComponentError {
  var sessionStartMessage: LocalizedStringResource {
    if isMissingSessionStartContent { return .sessionComponentStartWaiting }
    guard case let .invalidGraph(issues) = self else { return .recipeComponentInvalid }
    for issue in issues {
      switch issue {
      case .unavailable: continue
      case .workingScaleRequired: return .sessionComponentStartScale
      case .cycle: return .recipeComponentCycle
      case .invalidLink: return .recipeComponentInvalid
      case .expansionLimit: return .recipeComponentLimit
      }
    }
    return .recipeComponentInvalid
  }
}
