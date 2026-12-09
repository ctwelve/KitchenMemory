// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

/// Native text edits stay local to the form. Applying a valid amount and scale
/// is one structured draft operation, including adding or removing a value.
struct InstructionTemperatureEditor: View {
  let step: InstructionStep
  let edit: (RecipeDraftHistoryCommand) -> Void
  @Environment(\.locale) private var locale
  @State private var proposal: TemperatureProposal?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let formatted = step.temperature.flatMap(RecipePresentationFormatter(locale: locale).temperature) {
        Label(formatted, systemImage: "thermometer")
          .accessibilityLabel(Text(.recipeInstructionTemperature(temperature: formatted)))
      }
      Button(.recipeEditorInstructionTemperatureEdit) {
        proposal = TemperatureProposal(stepID: step.id, before: step.temperature)
      }
      .accessibilityIdentifier("edit-temperature-\(step.id.rawValue.uuidString)")
      .sheet(item: $proposal) { retained in
        NavigationStack {
          TemperatureForm(before: retained.before) { value in
            edit(.setInstructionTemperature(retained.stepID, from: retained.before, to: value))
            proposal = nil
          }
        }
        .frame(minWidth: 300, minHeight: 260)
      }
    }
  }
}

private struct TemperatureProposal: Identifiable {
  let id = UUID()
  let stepID: InstructionStep.ID
  let before: RecipeTemperature?
}

private struct TemperatureForm: View {
  let before: RecipeTemperature?
  let apply: (RecipeTemperature?) -> Void
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @State private var amount: String
  @State private var unit: RecipeTemperature.Unit?

  init(before: RecipeTemperature?, apply: @escaping (RecipeTemperature?) -> Void) {
    self.before = before
    self.apply = apply
    _unit = State(initialValue: before?.unit)
    let value = before?.value
    _amount = State(initialValue: value.map {
      $0.denominator == 1 ? String($0.numerator) : "\($0.numerator)/\($0.denominator)"
    } ?? "")
  }

  var body: some View {
    Form {
      EditorTextField(.recipeEditorInstructionTemperatureAmount, text: $amount)
      Picker(.recipeEditorInstructionTemperatureScale, selection: $unit) {
        Text(.recipeEditorInstructionTemperatureChooseScale).tag(nil as RecipeTemperature.Unit?)
        Text(.recipeEditorInstructionTemperatureCelsius).tag(Optional.some(RecipeTemperature.Unit.celsius))
        Text(.recipeEditorInstructionTemperatureFahrenheit).tag(Optional.some(RecipeTemperature.Unit.fahrenheit))
      }
      if before != nil {
        Button(.recipeEditorInstructionTemperatureRemove, role: .destructive) { apply(nil) }
      }
    }
    .formStyle(.grouped)
    .navigationTitle(.recipeEditorInstructionTemperatureEdit)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
      ToolbarItem(placement: .confirmationAction) {
        Button(.actionDone) {
          if let temperature { apply(temperature) }
        }
        .disabled(temperature == nil)
      }
    }
  }

  private var temperature: RecipeTemperature? {
    unit.flatMap { RecipeTemperature(authoredAmount: amount, unit: $0, locale: locale) }
  }
}
