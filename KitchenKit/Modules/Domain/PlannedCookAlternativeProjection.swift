// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

extension PlannedCookProjection {
  struct Alternatives {
    let groups: [IngredientAlternativeOptions]
    let byRow: [RecipeIngredient.ID: IngredientAlternativeOptions]
    let choiceIDs: [IngredientAlternative.ID: [PlannedCookOperation.ID]]
  }

  func projectedAlternatives(for ingredients: [RecipeIngredient]) -> Alternatives {
    let authored = IngredientAlternativeOptions.groups(in: ingredients)
    let choices = choiceEvidence.compactMap { operation -> (IngredientAlternative.ID, PlannedCookOperation)? in
      if case let .chooseAlternative(group, _) = operation.value { return (group, operation) }
      return nil
    }
    let grouped = Dictionary(grouping: choices, by: \.0).mapValues { maximal($0.map(\.1)) }
    let current = authored.map { group in
      guard let chosen = grouped[group.id], !chosen.isEmpty else { return group }
      let ids = Set(chosen.map { operation -> RecipeIngredient.ID? in
        if case let .chooseAlternative(_, option) = operation.value { return option }
        return nil
      })
      return group.choosing(ids.count == 1 ? ids.first.flatMap { $0 } : nil, conflicted: ids.count > 1)
    }
    return Alternatives(groups: current, byRow: Dictionary(
      uniqueKeysWithValues: current.flatMap { group in group.options.map { ($0.id, group) } }
    ), choiceIDs: grouped.mapValues { $0.map(\.id) })
  }
}
