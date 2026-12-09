// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalCookingResetTests: XCTestCase {
  func testFailedLocalCleanupKeepsSharedRecipeUntilResetRetry() throws {
    let store = ResetTimerStore()
    let app = try AppRuntime.testing(.init(library: .empty, cookingTimerStore: store))
    let recipe = try app.libraryModel.library.create(from: .init(
      title: "Keep until cleanup", ingredientLines: [], instructionLines: []))
    XCTAssertNotNil(app.cookingTimers.start(name: "Private timer", duration: 60,
      sessionID: UUID(), instructionID: nil))
    store.refusesWrites = true

    XCTAssertFalse(app.libraryModel.resetKitchen())
    XCTAssertNotNil(try app.recipeRepository.recipe(id: recipe.id))
    XCTAssertEqual(app.cookingTimers.timers.count, 1)

    store.refusesWrites = false
    XCTAssertTrue(app.libraryModel.resetKitchen())
    XCTAssertNil(try app.recipeRepository.recipe(id: recipe.id))
    XCTAssertTrue(try store.load().isEmpty)
    XCTAssertTrue(app.cookingTimers.timers.isEmpty)
  }

  func testFailedPlannedStartCleanupRetainsSharedPlanUntilRetry() throws {
    let store = ResetPlannedStartStore()
    let app = try AppRuntime.testing(.init(library: .empty, plannedStartStore: store))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup", ingredientLines: ["oil"]))
    let plan = try app.plannedCooks.create(id: .init(),
      selection: .init(recipeID: recipe.id, revisionID: recipe.revision.id))
    let intention = PlannedCookStartIntention(selection: .init(plan: plan))
    try store.save([plan.id: intention])
    store.refusesClear = true

    XCTAssertFalse(app.libraryModel.resetKitchen())
    XCTAssertNotNil(try app.recipeRepository.recipe(id: recipe.id))
    XCTAssertNotNil(try app.plannedCooks.plan(id: plan.id))
    XCTAssertEqual(try store.load()[plan.id], intention)

    store.refusesClear = false
    XCTAssertTrue(app.libraryModel.resetKitchen())
    XCTAssertNil(try app.plannedCooks.plan(id: plan.id))
    XCTAssertTrue(try store.load().isEmpty)
  }

  func testExplicitResetCanClearUnreadableTimerWork() throws {
    let store = ResetTimerStore()
    store.refusesReads = true
    let app = try AppRuntime.testing(.init(library: .empty, cookingTimerStore: store))
    XCTAssertTrue(app.cookingTimers.storageNeedsRecovery)

    XCTAssertTrue(app.libraryModel.resetKitchen())

    XCTAssertFalse(app.cookingTimers.storageNeedsRecovery)
    XCTAssertFalse(app.cookingTimers.storageFailed)
    store.refusesReads = false
    XCTAssertTrue(try store.load().isEmpty)
  }
}

@MainActor
private final class ResetTimerStore: CookingTimerStoring {
  var refusesWrites = false
  var refusesReads = false
  private var timers: [CookingTimer] = []
  func load() throws -> [CookingTimer] {
    if refusesReads { throw CocoaError(.fileReadCorruptFile) }
    return timers
  }
  func save(_ timers: [CookingTimer]) throws {
    if refusesWrites { throw CocoaError(.fileWriteUnknown) }
    self.timers = timers
  }
}

@MainActor
private final class ResetPlannedStartStore: PlannedCookStartStoring {
  var refusesClear = false
  private var pending: [PlannedCook.ID: PlannedCookStartIntention] = [:]
  func load() throws -> [PlannedCook.ID: PlannedCookStartIntention] { pending }
  func save(_ pending: [PlannedCook.ID: PlannedCookStartIntention]) throws { self.pending = pending }
  func clear() throws {
    if refusesClear { throw CocoaError(.fileWriteUnknown) }
    pending = [:]
  }
}
