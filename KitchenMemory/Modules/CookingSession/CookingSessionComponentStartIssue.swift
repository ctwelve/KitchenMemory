// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

extension RecipeComponentError {
  var canRetrySessionStart: Bool {
    guard case let .invalidGraph(issues) = self, !issues.isEmpty else { return false }
    return issues.contains { if case .unavailable = $0 { true } else { false } } && issues.allSatisfy {
      switch $0 {
      case .unavailable, .workingScaleRequired: true
      default: false
      }
    }
  }

  var sessionStartMessage: LocalizedStringResource {
    if canRetrySessionStart { return .sessionComponentStartWaiting }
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
