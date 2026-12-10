// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

enum CookingSessionMeasurementPanel: Hashable, Identifiable {
  case settings
  case sourceDefinition
  case ingredient(SessionIngredient.ID)

  var id: Self { self }
}

struct CookingSessionMeasurementSheet: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  let panel: CookingSessionMeasurementPanel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @State private var isChoosingDefinition = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          switch panel {
          case .settings: settings
          case .sourceDefinition: definitionOptions
          case .ingredient(let id):
            if let ingredient = projectedSession.snapshot.ingredientSections.lazy.flatMap(\.ingredients)
              .first(where: { $0.id == id }) {
              details(for: ingredient)
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
      }
      .navigationTitle(title)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button(.actionDone) { dismiss() } }
      }
    }
    .frame(minWidth: 300, minHeight: 360)
    .onDisappear {
      if panel == .sourceDefinition { model.dismissMeasurementDefinition(in: projectedSession) }
    }
  }

  private var title: LocalizedStringResource {
    switch panel {
    case .settings: .sessionConversionSettings
    case .sourceDefinition: .sessionConversionSourceDefinition
    case .ingredient: .sessionConversionIngredientDetails
    }
  }

  private var projectedSession: CookingSessionProjection {
    guard let current = model.currentSession, current.id == session.id else { return session }
    return current
  }

  private var reading: CookingSessionMeasurementReading {
    .init(session: projectedSession, preference: model.measurementPreference(for: projectedSession), locale: locale)
  }

  private var canEdit: Bool {
    model.currentSession?.id == session.id && projectedSession.lifecycle == .active
  }

  private var labels: CookingSessionMeasurementLabels { .init(locale: locale) }

  private var settings: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text(.sessionConversionSettingsExplanation)
      VStack(alignment: .leading, spacing: 12) {
        targetPicker(.sessionConversionMass, dimension: .mass)
        targetPicker(.sessionConversionVolume, dimension: .volume)
      }
      .disabled(!canEdit)
      if canEdit, reading.preference.sourceDefinition != nil || reading.needsSourceDefinition || isChoosingDefinition {
        sourceDefinitionControl
      }
    }
  }

  private func targetPicker(
    _ title: LocalizedStringResource, dimension: IngredientMeasurementUnit.Dimension
  ) -> some View {
    Picker(title, selection: Binding(
      get: { reading.preference[dimension] },
      set: { model.setMeasurementTarget($0, for: dimension, in: projectedSession) }
    )) {
      Text(.sessionConversionAsWritten).tag(nil as CookingSessionMeasurementTarget?)
      ForEach(targets(for: dimension), id: \.self) { target in
        Text(labels.target(target)).tag(Optional(target))
      }
    }
    .pickerStyle(.menu)
  }

  private func details(for ingredient: SessionIngredient) -> some View {
    let result = reading.result(for: ingredient)
    let formatter = RecipePresentationFormatter(locale: locale)
    let working = cookingSessionIngredientValue(ingredient, in: projectedSession)
    let originalAmount = formatter.ingredientAmount(ingredient.value) ?? formatter.ingredient(ingredient.value)
    let workingAmount = formatter.ingredientAmount(working) ?? formatter.ingredient(working)
    return VStack(alignment: .leading, spacing: 16) {
      detail(.sessionConversionOriginalAmount, value: originalAmount)
      detail(.sessionConversionWorkingAmount, value: workingAmount)
      if case .converted(let display) = result {
        let amount = labels.amount(display)
        let shown = display.source.position == .packageContents
          ? labels.companion(amount, position: .packageContents).localized(for: locale) : amount
        detail(.sessionConversionDisplayAmount, value: shown)
        detail(.sessionConversionRuleTitle, value: labels.rule(display).localized(for: locale))
        ForEach(definitionsUsed(in: display), id: \.self) { definition in
          detail(
            labels.definitionTitle(definition), value: labels.definitionCapacity(definition).localized(for: locale)
          )
        }
      }
      if canEdit, let source = IngredientMeasurementConversion.source(for: ingredient.value) {
        overridePicker(ingredient.id, dimension: source.unit.dimension)
        if result == .needsSourceDefinition || isChoosingDefinition { sourceDefinitionControl }
      }
    }
  }

  private func definitionsUsed(
    in display: IngredientMeasurementConversion.Display
  ) -> [IngredientCupSpoonDefinition] {
    [display.sourceDefinition, display.sourceDefinition == display.targetDefinition ? nil : display.targetDefinition]
      .compactMap { $0 }
  }

  private func detail(_ title: LocalizedStringResource, value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(.headline)
      Text(value)
    }
    .accessibilityElement(children: .combine)
  }

  private func overridePicker(
    _ ingredientID: SessionIngredient.ID, dimension: IngredientMeasurementUnit.Dimension
  ) -> some View {
    typealias Override = CookingSessionMeasurementPreference.Override
    return Picker(.sessionConversionIngredientUnit, selection: Binding(
      get: { reading.preference.overrides[ingredientID] },
      set: { model.setMeasurementOverride($0, for: ingredientID, in: projectedSession) }
    )) {
      Text(.sessionConversionUseSessionSetting).tag(nil as Override?)
      Text(.sessionConversionAsWritten).tag(Optional(Override.asWritten))
      ForEach(targets(for: dimension), id: \.self) { target in
        Text(labels.target(target)).tag(Optional(Override.target(target)))
      }
    }
    .pickerStyle(.menu)
  }

  private var sourceDefinitionControl: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let current = reading.preference.sourceDefinition {
        detail(.sessionConversionSourceDefinition, value: labels.definitionTitle(current).localized(for: locale))
      }
      if isChoosingDefinition {
        definitionOptions
      } else {
        Button(.sessionConversionChooseDefinition) { isChoosingDefinition = true }
      }
    }
  }

  private var definitionOptions: some View {
    let suggested = IngredientCupSpoonDefinition.suggested(for: .autoupdatingCurrent)
    return VStack(alignment: .leading, spacing: 12) {
      Text(.sessionConversionDefinitionExplanation)
      ForEach(IngredientCupSpoonDefinition.allCases, id: \.self) { definition in
        definitionButton(definition, isSuggested: definition == suggested)
      }
      Button(.sessionConversionKeepUnspecified) {
        model.dismissMeasurementDefinition(in: projectedSession)
        if panel == .sourceDefinition { dismiss() }
        isChoosingDefinition = false
      }
      .disabled(!canEdit || reading.preference.sourceDefinition != nil)
    }
  }

  private func definitionButton(_ definition: IngredientCupSpoonDefinition, isSuggested: Bool) -> some View {
    let isSelected = reading.preference.sourceDefinition == definition
    return Button {
      model.confirmMeasurementDefinition(definition, in: projectedSession)
      if panel == .sourceDefinition { dismiss() }
      isChoosingDefinition = false
    } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(labels.definitionTitle(definition)).font(.headline)
          if isSuggested { Text(.sessionConversionSuggested).font(.caption) }
          Text(labels.definitionCapacity(definition)).font(.caption)
        }
        Spacer()
        if isSelected { Image(systemName: "checkmark").accessibilityHidden(true) }
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.bordered)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .disabled(!canEdit)
  }

  private func targets(for dimension: IngredientMeasurementUnit.Dimension) -> [CookingSessionMeasurementTarget] {
    IngredientMeasurementUnit.allCases.filter { $0.dimension == dimension }.flatMap { unit in
      unit.requiresDefinition
        ? IngredientCupSpoonDefinition.allCases.map { .init(unit, definition: $0) }
        : [.init(unit)]
    }
  }
}
