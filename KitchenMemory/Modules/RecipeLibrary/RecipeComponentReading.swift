// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeComponentReading: View {
  let resolution: RecipeComponentResolution

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label(.recipeComponentsTitle, systemImage: "point.3.connected.trianglepath.dotted")
        .font(.headline)
        .accessibilityHeading(.h2)
      ForEach(resolution.occurrences, id: \.path) { occurrence in
        VStack(alignment: .leading, spacing: 3) {
          Text(occurrence.revision.title)
          Text(occurrence.link.quantity.originalText).font(.caption)
        }
        .padding(.leading, CGFloat(max(0, occurrence.path.count - 1) * 10))
      }
      ForEach(Array(resolution.issues.enumerated()), id: \.offset) { _, issue in
        RecipeComponentIssueMessage(issue: issue, choices: [])
          .foregroundStyle(.secondary)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("recipe-component-list")
  }
}

struct RecipeComponentIssueMessage: View {
  let issue: RecipeComponentIssue
  let choices: [StoredRecipe]

  var body: some View {
    switch issue {
    case .cycle(_, let recipes):
      let titles = recipes.compactMap { id in choices.first { $0.id == id }?.revision.title }
      VStack(alignment: .leading) {
        Text(.recipeComponentCycle)
        if titles.count == recipes.count { Text(titles.joined(separator: " → ")) }
      }
    case .unavailable: Text(.recipeComponentUnavailable)
    case .workingScaleRequired: Text(.recipeComponentNeedsScale)
    case .invalidLink: Text(.recipeComponentInvalid)
    case .expansionLimit: Text(.recipeComponentLimit)
    }
  }
}
