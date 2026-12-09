// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct PlannedCookIngredientRow: View {
  let row: PlannedCookIngredient
  let apply: (PlannedCookChange) -> Void
  let canChange: Bool
  @Environment(\.locale) private var locale
  @State private var editsRequest = false
  private let options: [PlannedCookDecision] = [.unchecked, .haveIt, .needToBuy(.requirement), .skip]

  var body: some View {
    let formatter = RecipePresentationFormatter(locale: locale)
    let before = row.previousRequirements.filter { !row.isRemoved || $0 != row.ingredient }
    VStack(alignment: .leading, spacing: 8) {
      Text(formatter.ingredient(row.ingredient))
      if row.isRemoved {
        Text(PlanningString.removed).foregroundStyle(.secondary)
      } else if !row.participatesInRequirements {
        Text(.ingredientChoiceInactive).foregroundStyle(.secondary)
      }
      if !before.isEmpty || !row.previousChoices.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          Text(PlanningString.previousChoices).font(.caption)
          ForEach(Array(before.enumerated()), id: \.offset) { _, previous in
            Text(formatter.ingredient(previous))
            ForEach(row.previousChoices.filter { $0.ingredient == previous }) { choice in choiceText(choice.decision) }
          }
          ForEach(row.previousChoices.filter { !before.contains($0.ingredient) }) { choice in
            if choice.ingredient != row.ingredient { Text(formatter.ingredient(choice.ingredient)) }
            choiceText(choice.decision)
          }
          if let difference = row.requirementDifference {
            differenceText(difference)
          }
        }
        .foregroundStyle(.secondary)
      }
      if row.decision == nil {
        Text(PlanningString.competingChoices).foregroundStyle(.secondary)
        ForEach(row.choices) { choice in choiceText(choice.decision).foregroundStyle(.secondary) }
      }
      if !row.isRemoved {
        Menu {
          ForEach(options, id: \.label.key) { choice in
            Button(choice.label) {
              apply(.readiness(row.id, choice))
            }
          }
          Button(PlanningString.editRequest) { editsRequest = true }
        } label: {
          choiceText(row.decision).font(.subheadline)
        }
        .disabled(!canChange)
        .accessibilityHint(Text(PlanningString.readiness))
      }
    }
    .accessibilityElement(children: .contain)
    .sheet(isPresented: $editsRequest) {
      PlanningAmountEditor(
        title: PlanningString.editRequest, ingredient: row.ingredient,
        initialRequest: row.decision?.request, allowsWording: true
      ) { amount in
        apply(.readiness(row.id, .needToBuy(amount)))
      }
    }
  }

  private func differenceText(_ difference: PlannedCookQuantityDifference) -> some View {
    let formatter = RecipePresentationFormatter(locale: locale)
    return switch difference {
    case let .increased(amount):
      LabeledContent(PlanningString.increased, value: formatter.yield(quantity: amount.quantity, unitText: amount.unit))
    case let .decreased(amount):
      LabeledContent(PlanningString.decreased, value: formatter.yield(quantity: amount.quantity, unitText: amount.unit))
    }
  }

  @ViewBuilder
  private func choiceText(_ choice: PlannedCookDecision?) -> some View {
    let formatter = RecipePresentationFormatter(locale: locale)
    switch choice?.request {
    case let .exact(amount):
      LabeledContent(PlanningString.needToBuy, value: formatter.yield(quantity: amount.quantity, unitText: amount.unit))
    case let .wording(text):
      LabeledContent(PlanningString.needToBuy, value: text)
    default:
      Text(choice?.label ?? PlanningString.competingChoices)
    }
  }
}

private extension PlannedCookDecision {
  var label: LocalizedStringResource {
    switch self {
    case .unchecked: PlanningString.unchecked
    case .haveIt: PlanningString.haveIt
    case .needToBuy: PlanningString.needToBuy
    case .skip: PlanningString.skip
    }
  }

  var request: PlannedCookRequest? {
    if case let .needToBuy(request) = self { request } else { nil }
  }
}
