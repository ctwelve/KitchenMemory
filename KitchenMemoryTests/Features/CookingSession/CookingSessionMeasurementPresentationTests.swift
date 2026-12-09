// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class SessionMeasurementPresentationTests: XCTestCase {
  private let english = Locale(identifier: "en_US")

  func testPreferencesStayOnTheDeviceAndSessionAcrossRelaunchAndLifecycle() throws {
    let app = try AppRuntime.testing()
    app.libraryModel.loadIfNeeded()
    let recipe = try XCTUnwrap(app.libraryModel.selectedRecipe)
    let defaults = try makeTestUserDefaults(suiteNamePrefix: "SessionMeasurement").defaults
    let store = DefaultsCookingSessionPresentationStore(defaults: defaults)
    let model = CookingSessionPresentationModel(sessions: app.cookingSessions, store: store)
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let target = CookingSessionMeasurementTarget(.gram)

    XCTAssertNil(model.readingPreference(for: session).measurement)
    model.setMeasurementTarget(target, for: .mass, in: session)
    model.dismissMeasurementDefinition(in: session)
    let savedDismissal = store.readingPreferences.first { $0.sessionID == session.id }?.measurement
    XCTAssertEqual(savedDismissal?.dismissedSourceDefinition, true)
    model.confirmMeasurementDefinition(.australian, in: session)
    let selected = model.measurementPreference(for: session)
    XCTAssertEqual(selected.mass, target)
    XCTAssertEqual(selected.sourceDefinition, .australian)
    XCTAssertFalse(selected.dismissedSourceDefinition)
    XCTAssertEqual(model.currentSession, session)
    XCTAssertTrue(model.pendingCommands.isEmpty)
    XCTAssertTrue(model.stopCurrentSession())
    XCTAssertEqual(model.measurementPreference(for: try XCTUnwrap(model.currentSession)), selected)
    XCTAssertTrue(model.resumeCurrentSession())
    XCTAssertTrue(model.start(from: recipe))
    let newSession = try XCTUnwrap(model.currentSession)
    XCTAssertNotEqual(newSession.id, session.id)
    XCTAssertNil(model.readingPreference(for: newSession).measurement)
    XCTAssertTrue(model.select(nil))
    XCTAssertTrue(model.select(session.id))

    let reopened = CookingSessionPresentationModel(sessions: app.cookingSessions, store: store)
    reopened.loadIfNeeded()
    XCTAssertEqual(reopened.measurementPreference(for: try XCTUnwrap(reopened.currentSession)), selected)
    let otherDevice = CookingSessionPresentationModel(
      sessions: app.cookingSessions, store: VolatileCookingSessionPresentationStore()
    )
    XCTAssertNil(otherDevice.readingPreference(for: session).measurement)
    XCTAssertTrue(reopened.finishCurrentSession())
    let finished = try XCTUnwrap(reopened.finishedSessions.first { $0.id == session.id })
    XCTAssertEqual(reopened.measurementPreference(for: finished), selected)
    reopened.setMeasurementTarget(nil, for: .mass, in: finished)
    XCTAssertEqual(reopened.measurementPreference(for: finished), selected)
    XCTAssertTrue(reopened.continueSession(session.id))
    let continued = try XCTUnwrap(reopened.currentSession)
    XCTAssertNotEqual(continued.id, session.id)
    XCTAssertNil(reopened.readingPreference(for: continued).measurement)
  }

  func testPartialConversionAndExplicitDefinitionsWinAfterRegionChanges() {
    let bare = ingredient("cup")
    let explicit = ingredient("US labeling cup")
    let known = ingredient("L")
    let informal = ingredient("dash")
    let session = projection([bare, explicit, known, informal])
    var preference = CookingSessionMeasurementPreference(volume: .init(.milliliter))
    let unresolved = CookingSessionMeasurementReading(session: session, preference: preference, locale: english)

    XCTAssertTrue(unresolved.shouldOfferSourceDefinition)
    XCTAssertEqual(unresolved.result(for: bare), .needsSourceDefinition)
    XCTAssertEqual(unresolved.row(for: explicit).line, "240 mL oil")
    XCTAssertEqual(unresolved.row(for: known).line, "1000 mL oil")
    XCTAssertEqual(unresolved.row(for: informal).line, "1 dash oil")

    preference.dismissedSourceDefinition = true
    let dismissed = CookingSessionMeasurementReading(session: session, preference: preference, locale: english)
    XCTAssertFalse(dismissed.shouldOfferSourceDefinition)
    XCTAssertTrue(dismissed.needsSourceDefinition)
    XCTAssertEqual(dismissed.row(for: bare).line, "1 cup oil")

    preference.sourceDefinition = .australian
    let changedRegion = CookingSessionMeasurementReading(
      session: session, preference: preference, locale: Locale(identifier: "de_DE")
    )
    XCTAssertFalse(changedRegion.needsSourceDefinition)
    XCTAssertEqual(changedRegion.row(for: bare).line, "250 mL oil")
    XCTAssertEqual(changedRegion.row(for: explicit).line, "240 mL oil")
  }

  func testRowOverridesCanInheritReplaceOrHoldAuthoredAmounts() throws {
    let inherit = ingredient("kg")
    let keep = ingredient("kg")
    let replace = ingredient("kg")
    let session = projection([inherit, keep, replace])
    var preference = CookingSessionMeasurementPreference(mass: .init(.gram))
    preference.overrides[keep.id] = .asWritten
    preference.overrides[replace.id] = .target(.init(.pound))
    let data = try PropertyListEncoder().encode(CookingSessionReadingPreference(
      sessionID: session.id, measurement: preference
    ))
    let retained = try PropertyListDecoder().decode(CookingSessionReadingPreference.self, from: data)
    let reading = CookingSessionMeasurementReading(
      session: session, preference: try XCTUnwrap(retained.measurement), locale: english
    )

    XCTAssertEqual(reading.row(for: inherit).line, "1000 g oil")
    XCTAssertEqual(reading.row(for: keep).line, "1 kg oil")
    XCTAssertEqual(reading.row(for: replace).line, "about 2.2 lb oil")
    XCTAssertEqual(retained.measurement, preference)
  }

  func testOlderReadingPreferencesStillDecodeWithAuthoredUnits() throws {
    struct LegacyPreference: Encodable {
      let sessionID: CookingSession.ID
      let keepsScreenAwake: Bool
    }
    let id = CookingSession.ID()
    let data = try PropertyListEncoder().encode(LegacyPreference(sessionID: id, keepsScreenAwake: false))

    let decoded = try PropertyListDecoder().decode(CookingSessionReadingPreference.self, from: data)

    XCTAssertEqual(decoded.sessionID, id)
    XCTAssertFalse(decoded.keepsScreenAwake)
    XCTAssertNil(decoded.measurement)
  }

  func testDisplaysPackageContentsWithTheWorkingCountAndKeepsCustomWording() {
    var package = ingredient("cans")
    package.value.package = .init(quantity: .init(kind: .exact, lowerBound: .init(numerator: 6)), unitText: "oz.")
    package.value.ingredientText = "tomatoes"
    var custom = ingredient("kg")
    custom.value.presentationMode = .custom
    custom.value.customDisplayText = "Oil from the large bottle"
    var customPackage = ingredient("cans")
    customPackage.value.package = package.value.package
    customPackage.value.presentationMode = .custom
    customPackage.value.customDisplayText = "Use two of the small cans"
    let session = CookingSessionProjection(
      id: .init(), snapshot: projection([package, custom, customPackage]).snapshot,
      workingScale: .init(quantities: [
        .init(ingredientID: package.id, quantity: .init(kind: .exact, lowerBound: .init(numerator: 2))),
      ])
    )
    let reading = CookingSessionMeasurementReading(
      session: session, preference: .init(mass: .init(.gram)), locale: english
    )

    XCTAssertEqual(reading.row(for: package).line, "2 (about 170 g) cans tomatoes")
    XCTAssertNil(reading.row(for: package).companion)
    XCTAssertEqual(reading.row(for: custom).line, "Oil from the large bottle")
    XCTAssertEqual(reading.row(for: custom).companion, "Converted: 1000 g")
    XCTAssertEqual(reading.row(for: customPackage).line, "Use two of the small cans")
    XCTAssertEqual(reading.row(for: customPackage).companion, "Per package: about 170 g")
    XCTAssertEqual(session.snapshot.ingredientSections.first?.ingredients, [package, custom, customPackage])
  }

  private func ingredient(_ unit: String) -> SessionIngredient {
    .init(sourceIngredientID: nil, value: RecipeIngredient(
      originalText: "1 \(unit) oil", quantity: .init(kind: .exact, lowerBound: .init(numerator: 1)),
      unitText: unit, ingredientText: "oil", parseState: .reviewed
    ))
  }

  private func projection(_ ingredients: [SessionIngredient]) -> CookingSessionProjection {
    .init(id: .init(), snapshot: .init(
      title: "Soup", ingredientSections: [.init(title: nil, ingredients: ingredients)]
    ))
  }
}
