// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

struct CookingSessionMeasurementReading {
  let session: CookingSessionProjection
  let preference: CookingSessionMeasurementPreference
  let locale: Locale

  var needsSourceDefinition: Bool {
    guard preference.sourceDefinition == nil else { return false }
    return session.snapshot.ingredientSections.contains { section in
      section.ingredients.contains { result(for: $0) == .needsSourceDefinition }
    }
  }

  var shouldOfferSourceDefinition: Bool {
    !preference.dismissedSourceDefinition && needsSourceDefinition
  }

  func result(for ingredient: SessionIngredient) -> IngredientMeasurementConversion.Result {
    guard let source = IngredientMeasurementConversion.source(for: ingredient.value),
          let target = preference.target(for: ingredient.id, dimension: source.unit.dimension) else {
      return .unchanged
    }
    return IngredientMeasurementConversion.convert(
      ingredient.value, workingQuantity: cookingSessionIngredientValue(ingredient, in: session).quantity,
      to: target.unit, sourceDefinition: preference.sourceDefinition,
      targetDefinition: target.definition, locale: locale
    )
  }

  func row(for ingredient: SessionIngredient) -> Row {
    let formatter = RecipePresentationFormatter(locale: locale)
    let value = cookingSessionIngredientValue(ingredient, in: session)
    let result = result(for: ingredient)
    guard case .converted(let display) = result else {
      return Row(line: formatter.ingredient(value), companion: nil, result: result)
    }
    let labels = CookingSessionMeasurementLabels(locale: locale)
    let amount = labels.amount(display)
    if let line = formatter.ingredient(value, substituting: display.source.position, with: amount) {
      return Row(line: line, companion: nil, result: result)
    }
    return Row(
      line: formatter.ingredient(value),
      companion: labels.companion(amount, position: display.source.position).localized(for: locale),
      result: result
    )
  }

  struct Row {
    let line: String
    let companion: String?
    let result: IngredientMeasurementConversion.Result

    var accessibilityText: String { [line, companion].compactMap { $0 }.joined(separator: ". ") }
  }
}

@MainActor
extension CookingSessionPresentationModel {
  func measurementPreference(for session: CookingSessionProjection) -> CookingSessionMeasurementPreference {
    readingPreference(for: session).measurement ?? .init()
  }

  func setMeasurementTarget(
    _ target: CookingSessionMeasurementTarget?,
    for dimension: IngredientMeasurementUnit.Dimension,
    in session: CookingSessionProjection
  ) {
    guard target?.isValid(for: dimension) != false else { return }
    changeMeasurementPreference(in: session) { $0[dimension] = target }
  }

  func setMeasurementOverride(
    _ choice: CookingSessionMeasurementPreference.Override?,
    for ingredientID: SessionIngredient.ID,
    in session: CookingSessionProjection
  ) {
    guard let currentSession, currentSession.id == session.id,
          let ingredient = currentSession.snapshot.ingredientSections.lazy.flatMap(\.ingredients).first(where: {
            $0.id == ingredientID
          }), let source = IngredientMeasurementConversion.source(for: ingredient.value) else { return }
    if case .target(let target) = choice, !target.isValid(for: source.unit.dimension) { return }
    changeMeasurementPreference(in: session) { $0.overrides[ingredientID] = choice }
  }

  func confirmMeasurementDefinition(_ definition: IngredientCupSpoonDefinition, in session: CookingSessionProjection) {
    changeMeasurementPreference(in: session) {
      $0.sourceDefinition = definition
      $0.dismissedSourceDefinition = false
    }
  }

  func dismissMeasurementDefinition(in session: CookingSessionProjection) {
    changeMeasurementPreference(in: session) {
      guard $0.sourceDefinition == nil else { return }
      $0.dismissedSourceDefinition = true
    }
  }

  private func changeMeasurementPreference(
    in session: CookingSessionProjection, _ change: (inout CookingSessionMeasurementPreference) -> Void
  ) {
    guard let currentSession, currentSession.id == session.id, currentSession.lifecycle == .active else { return }
    var reading = readingPreference(for: currentSession)
    var measurement = reading.measurement ?? .init()
    change(&measurement)
    guard measurement != (reading.measurement ?? .init()) else { return }
    reading.measurement = measurement
    saveReadingPreference(reading)
  }
}

struct CookingSessionMeasurementLabels {
  let locale: Locale

  func amount(_ display: IngredientMeasurementConversion.Display) -> String {
    let range = display.upper.map {
      LocalizedStringResource.sessionConversionRangeLabel(lower: display.lower, upper: $0).localized(for: locale)
    } ?? display.lower
    let amount = LocalizedStringResource.sessionConversionAmountLabel(
      value: range, unit: unitName(display.target, style: .short)).localized(for: locale)
    return display.isApproximate
      ? LocalizedStringResource.recipePresentationQuantityApproximate(value: amount).localized(for: locale)
      : amount
  }

  func companion(_ amount: String, position: IngredientMeasurementConversion.Position) -> LocalizedStringResource {
    switch position {
    case .amount: .sessionConversionCompanion(amount: amount)
    case .packageContents: .sessionConversionPackageCompanion(amount: amount)
    }
  }

  func target(_ target: CookingSessionMeasurementTarget) -> String {
    let unit = unitName(target.unit, style: .long)
    guard let definition = target.definition else { return unit }
    return LocalizedStringResource.sessionConversionTargetLabel(
      unit: unit, definition: definitionTitle(definition).localized(for: locale)).localized(for: locale)
  }

  func definitionTitle(_ definition: IngredientCupSpoonDefinition) -> LocalizedStringResource {
    switch definition {
    case .usCustomary: .sessionConversionDefinitionUsCustomary
    case .usLabeling: .sessionConversionDefinitionUsLabeling
    case .metric: .sessionConversionDefinitionMetric
    case .australian: .sessionConversionDefinitionAustralian
    }
  }

  func definitionCapacity(_ definition: IngredientCupSpoonDefinition) -> LocalizedStringResource {
    .sessionConversionDefinitionCapacity(
      cup: capacity(.cup, definition), tablespoon: capacity(.tablespoon, definition),
      teaspoon: capacity(.teaspoon, definition)
    )
  }

  func rule(_ display: IngredientMeasurementConversion.Display) -> LocalizedStringResource {
    .sessionConversionRule(
      source: target(.init(display.source.unit, definition: display.sourceDefinition)),
      target: target(.init(display.target, definition: display.targetDefinition))
    )
  }

  private func capacity(
    _ unit: IngredientMeasurementUnit, _ definition: IngredientCupSpoonDefinition
  ) -> String {
    // All three capacity variants are defined for every supported convention.
    guard let value = definition.milliliters(for: unit) else { return "" }
    return value.formatted(.number.grouping(.never).precision(.significantDigits(1...12)).locale(locale))
  }

  private func unitName(_ unit: IngredientMeasurementUnit, style: Formatter.UnitStyle) -> String {
    let native: Dimension = switch unit {
    case .gram: UnitMass.grams
    case .kilogram: UnitMass.kilograms
    case .ounce: UnitMass.ounces
    case .pound: UnitMass.pounds
    case .milliliter: UnitVolume.milliliters
    case .liter: UnitVolume.liters
    case .cup: UnitVolume.cups
    case .tablespoon: UnitVolume.tablespoons
    case .teaspoon: UnitVolume.teaspoons
    }
    if style == .short, !unit.requiresDefinition { return native.symbol }
    let formatter = MeasurementFormatter()
    formatter.locale = locale
    formatter.unitStyle = style
    formatter.unitOptions = .providedUnit
    let label = formatter.string(from: native)
    // An informal regional pound can mean 500 g. Make the selected unit clear.
    return style == .long && (unit == .ounce || unit == .pound) ? "\(label) (\(native.symbol))" : label
  }
}
