// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct IngredientAlternativeChoiceControl: View {
  let group: IngredientAlternativeOptions
  let enabled: Bool
  var optionText: ((RecipeIngredient) -> String)?
  let choose: (RecipeIngredient.ID?) -> Void
  @Environment(\.locale) private var locale

  var body: some View {
    if enabled {
      Menu {
        ForEach(group.options) { ingredient in
          Button {
            choose(ingredient.id)
          } label: {
            if group.selectedOptionID == ingredient.id {
              Label(describe(ingredient), systemImage: "checkmark")
            } else { Text(describe(ingredient)) }
          }
          .disabled(!group.hasCompetingChoices && group.selectedOptionID == ingredient.id)
        }
        Button(.ingredientChoiceUndecided) { choose(nil) }
          .disabled(!group.hasCompetingChoices && group.selectedOptionID == nil)
      } label: {
        summary
      }
      .accessibilityHint(Text(optionNames))
    } else {
      summary
    }
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(optionNames).font(.caption).foregroundStyle(.secondary)
      if group.hasCompetingChoices {
        Text(.ingredientChoiceConflict)
      } else if let selected = group.options.first(where: { $0.id == group.selectedOptionID }) {
        Text(describe(selected))
      } else {
        Text(.ingredientChoiceUndecided)
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var optionNames: String {
    let list = ListFormatter()
    list.locale = locale
    let names = group.options.map { $0.ingredientText ?? $0.originalText }
    return list.string(from: names) ?? names.joined(separator: ", ")
  }

  private func describe(_ ingredient: RecipeIngredient) -> String {
    optionText?(ingredient) ?? RecipePresentationFormatter(locale: locale).ingredient(ingredient)
  }
}
