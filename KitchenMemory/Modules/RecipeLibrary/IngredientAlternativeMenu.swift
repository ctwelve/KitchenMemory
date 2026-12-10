// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct IngredientAlternativeLabel: View {
  let row: RecipeIngredient
  let rows: [RecipeIngredient]
  @Environment(\.locale) private var locale

  var body: some View {
    if let membership = row.alternative,
       rows.lazy.filter({ $0.alternative?.groupID == membership.groupID }).prefix(2).count == 2,
       let first = rows.firstIndex(where: { $0.alternative?.groupID == membership.groupID }) {
      let number = (first + 1).formatted(.number.locale(locale))
      let label: LocalizedStringResource = membership.isDefault
        ? .recipeAlternativesDefaultGroup(number: number) : .recipeAlternativesGroup(number: number)
      Text(label).font(.caption).foregroundStyle(.secondary)
    }
  }
}

struct IngredientAlternativeMenu: View {
  let row: RecipeIngredient
  let rows: [RecipeIngredient]
  let apply: (RecipeDraftHistoryCommand) -> Void
  @Environment(\.locale) private var locale

  var body: some View {
    let group = row.alternative?.groupID ?? IngredientAlternative.ID()
    let members = rows.filter { $0.alternative?.groupID == group }
    let ids = Set(members.map(\.id)).union([row.id])
    let preferred = members.first { $0.alternative?.isDefault == true }?.id
    let candidates = rows.filter { $0.id != row.id && $0.alternative == nil && $0.hasMeaningfulDisplayContent }
    if row.alternative != nil || !candidates.isEmpty {
      IngredientAlternativeLabel(row: row, rows: rows)
      Menu {
        if !candidates.isEmpty {
          Section(.recipeAlternativesAdd) {
            ForEach(candidates) { option in
              Button(RecipePresentationFormatter(locale: locale).ingredient(option)) {
                apply(.alternatives(group, options: ids.union([option.id]), preferred: preferred))
              }
            }
          }
        }
        if row.alternative != nil {
          if ids.count > 1 {
            Button(preferred == row.id ? .recipeAlternativesClear : .recipeAlternativesPrefer) {
              apply(.alternatives(group, options: ids, preferred: preferred == row.id ? nil : row.id))
            }
          }
          Button(.recipeAlternativesDetach) {
            let others = ids.count > 2 ? ids.subtracting([row.id]) : []
            apply(.alternatives(group, options: others,
              preferred: preferred.flatMap { others.contains($0) ? $0 : nil }))
          }
        }
      } label: {
        Label(.recipeAlternativesEdit, systemImage: "arrow.triangle.branch")
      }
    }
  }
}
