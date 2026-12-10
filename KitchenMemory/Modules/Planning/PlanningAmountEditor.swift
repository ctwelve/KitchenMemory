// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct PlanningAmountEditor: View {
  enum Mode { case requirement, exact, wording }

  let title: LocalizedStringResource
  let ingredient: RecipeIngredient
  let allowsWording: Bool
  let apply: (PlannedCookRequest) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @State private var mode: Mode
  @State private var numerator: Int
  @State private var denominator: Int
  @State private var unit: String
  @State private var wording: String

  init(
    title: LocalizedStringResource, ingredient: RecipeIngredient, initialRequest: PlannedCookRequest?,
    allowsWording: Bool, apply: @escaping (PlannedCookRequest) -> Void
  ) {
    self.title = title
    self.ingredient = ingredient
    self.allowsWording = allowsWording
    self.apply = apply
    var initialMode: Mode = allowsWording ? .requirement : .exact
    var quantity = RationalQuantity(numerator: 1)
    var initialUnit = ingredient.unitText ?? ""
    var text = ""
    switch initialRequest {
    case let .wording(wording):
      initialMode = .wording
      text = wording
    case let .exact(amount):
      initialMode = .exact
      quantity = amount.quantity
      initialUnit = amount.unit ?? ""
    case .requirement, nil:
      break
    }
    _mode = State(initialValue: initialMode)
    _numerator = State(initialValue: quantity.numerator)
    _denominator = State(initialValue: quantity.denominator)
    _unit = State(initialValue: initialUnit)
    _wording = State(initialValue: text)
  }

  var body: some View {
    NavigationStack {
      Form {
        Text(RecipePresentationFormatter(locale: locale).ingredient(ingredient))
        if allowsWording {
          Picker(PlanningString.amount, selection: $mode) {
            Text(PlanningString.requirement).tag(Mode.requirement)
            Text(PlanningString.exact).tag(Mode.exact)
            Text(PlanningString.wording).tag(Mode.wording)
          }
        }
        switch mode {
        case .requirement:
          EmptyView()
        case .exact:
          TextField(.recipeEditorQuantityNumeratorField, value: $numerator, format: .number)
          TextField(.recipeEditorQuantityDenominatorField, value: $denominator, format: .number)
          TextField(PlanningString.unit, text: $unit)
        case .wording:
          TextField(PlanningString.wording, text: $wording)
        }
      }
      .navigationTitle(title)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(.actionDone) {
            if let amount { apply(amount); dismiss() }
          }
          .disabled(amount == nil)
        }
      }
    }
#if os(macOS)
    .frame(minWidth: 410, minHeight: 320)
#endif
  }

  private var amount: PlannedCookRequest? {
    switch mode {
    case .requirement: .requirement
    case .exact:
      numerator > 0 && denominator > 0
        ? .exact(.init(quantity: .init(numerator: numerator, denominator: denominator),
                       unit: unit.isEmpty ? nil : unit))
        : nil
    case .wording: wording.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .wording(wording)
    }
  }
}
