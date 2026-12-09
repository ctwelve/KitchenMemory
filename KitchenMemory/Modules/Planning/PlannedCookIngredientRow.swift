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
    VStack(alignment: .leading, spacing: 8) {
      Text(RecipePresentationFormatter(locale: locale).ingredient(row.ingredient))
      if row.isRemoved {
        Text(PlanningString.removed).foregroundStyle(.secondary)
      } else if !row.participatesInRequirements {
        Text(.ingredientChoiceInactive).foregroundStyle(.secondary)
      }
      if !row.previousChoices.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          Text(PlanningString.previousChoices).font(.caption)
          ForEach(row.previousChoices) { choice in choiceText(choice.decision) }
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
