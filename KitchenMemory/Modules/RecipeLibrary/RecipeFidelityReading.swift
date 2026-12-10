// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeEquipmentReading: View {
  let item: EquipmentItem
  var isBulleted = false
  @Environment(\.locale) private var locale

  var body: some View {
    let equipment = RecipePresentationFormatter(locale: locale).equipment(item)
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      if isBulleted {
        Image(systemName: "circle.fill")
          .font(.system(size: 6, weight: .semibold))
          .foregroundStyle(Color("AccentColor"))
          .accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(equipment.wording).textSelection(.enabled)
        if let detail = equipment.quantityDetail {
          Text(detail).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }
}

struct RecipeStepTemperatureReading: View {
  let value: RecipeTemperature?
  @Environment(\.locale) private var locale

  var body: some View {
    if let formatted = value.flatMap(RecipePresentationFormatter(locale: locale).temperature) {
      Label(formatted, systemImage: "thermometer")
        .accessibilityLabel(Text(.recipeInstructionTemperature(temperature: formatted)))
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }
}
