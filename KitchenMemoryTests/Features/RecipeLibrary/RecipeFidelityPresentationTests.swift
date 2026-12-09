// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class RecipeFidelityPresentationTests: XCTestCase {
  func testTemperatureRenderingKeepsExactSignValueAndAuthoredScale() {
    let locale = Locale(identifier: "en-US")
    let formatter = RecipePresentationFormatter(locale: locale)
    let temperature = RecipeTemperature(value: .init(numerator: -11, denominator: 2), unit: .celsius)
    XCTAssertEqual(formatter.temperature(temperature), "-5 1/2 °C")
    XCTAssertEqual(formatter.temperature(.init(value: .init(numerator: 350), unit: .fahrenheit)), "350 °F")
    let step = InstructionStep(text: "Keep the authored directions.", temperature: temperature)
    let spoken = RecipeInstructionAccessibilityFormatter(locale: locale).label(number: 1, step: step)
    XCTAssertTrue(spoken.contains("Keep the authored directions."))
    XCTAssertTrue(spoken.contains("Temperature: -5 1/2 °C."))
  }

  func testEquipmentCopyShowsExplicitQuantitiesWithoutReplacingOriginalWording() {
    let formatter = RecipePresentationFormatter(locale: Locale(identifier: "en-US"))
    let count = QuantityExpression(kind: .exact, lowerBound: .init(numerator: 2))
    let named = formatter.equipment(EquipmentItem(originalText: "mixing bowls", quantity: count, name: "mixing bowls"))
    XCTAssertEqual(named.wording, "2 mixing bowls")
    XCTAssertNil(named.quantityDetail)
    let described = formatter.equipment(
      EquipmentItem(originalText: "Something broad works too", quantity: count, name: "skillets")
    )
    XCTAssertEqual(described.wording, "Something broad works too")
    XCTAssertEqual(described.quantityDetail, "Quantity: 2")
    let uncertain = formatter.equipment(EquipmentItem(originalText: "a wide pan, if available", name: ""))
    XCTAssertEqual(uncertain.wording, "a wide pan, if available")
    XCTAssertNil(uncertain.quantityDetail)
  }
}
