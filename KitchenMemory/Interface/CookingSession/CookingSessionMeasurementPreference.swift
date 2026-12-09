// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit

/// A display unit with its own convention if it is a cup or spoon.
nonisolated struct CookingSessionMeasurementTarget: Codable, Hashable {
  let unit: IngredientMeasurementUnit
  let definition: IngredientCupSpoonDefinition?

  init(_ unit: IngredientMeasurementUnit, definition: IngredientCupSpoonDefinition? = nil) {
    self.unit = unit
    self.definition = unit.requiresDefinition ? definition : nil
  }

  func isValid(for dimension: IngredientMeasurementUnit.Dimension) -> Bool {
    unit.dimension == dimension && unit.requiresDefinition == (definition != nil)
  }
}

/// Missing choices keep the authored unit. An absent row override inherits the Session choice.
nonisolated struct CookingSessionMeasurementPreference: Codable, Equatable {
  enum Override: Codable, Hashable {
    case asWritten
    case target(CookingSessionMeasurementTarget)
  }

  var mass: CookingSessionMeasurementTarget?
  var volume: CookingSessionMeasurementTarget?
  var overrides: [SessionIngredient.ID: Override] = [:]
  var sourceDefinition: IngredientCupSpoonDefinition?
  var dismissedSourceDefinition = false

  subscript(dimension: IngredientMeasurementUnit.Dimension) -> CookingSessionMeasurementTarget? {
    get { dimension == .mass ? mass : volume }
    set {
      switch dimension {
      case .mass: mass = newValue
      case .volume: volume = newValue
      }
    }
  }

  func target(
    for ingredientID: SessionIngredient.ID, dimension: IngredientMeasurementUnit.Dimension
  ) -> CookingSessionMeasurementTarget? {
    let selected: CookingSessionMeasurementTarget?
    switch overrides[ingredientID] {
    case .asWritten: selected = nil
    case .target(let target): selected = target
    case nil: selected = self[dimension]
    }
    return selected.flatMap { $0.isValid(for: dimension) ? $0 : nil }
  }
}
