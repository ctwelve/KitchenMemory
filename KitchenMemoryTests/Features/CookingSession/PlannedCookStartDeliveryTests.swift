// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class PlannedCookStartDeliveryTests: XCTestCase {
  func testUnreadablePendingStartIsPreservedAndNoSessionIsAdmitted() throws {
    let app = try AppRuntime.testing()
    let recipe = try app.libraryModel.library.create(from: RecipeDraft(title: "Soup", ingredientLines: ["oil"]))
    let plan = try app.plannedCooks.create(
      id: .init(), selection: .init(recipeID: recipe.id, revisionID: recipe.revision.id)
    )
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("PlannedStarts.json")
    let retained = Data("{incomplete delivery record".utf8)
    try retained.write(to: url)
    let delivery = PlannedCookStartDelivery(service: app.plannedCooks, store: FilePlannedCookStartStore(url: url))

    XCTAssertThrowsError(try delivery.start(plan))
    XCTAssertEqual(try Data(contentsOf: url), retained)
    XCTAssertEqual(try app.plannedCooks.plan(id: plan.id)?.sessionLinks, [])
    XCTAssertTrue(try app.cookingSessions.sessions(for: recipe.id).isEmpty)
  }

  func testRelaunchRetriesTheExactPlannedStartWithItsComponentChoice() throws {
    let fixture = try ComponentFixture()
    defer { fixture.removeFiles() }
    let plans = InterruptingPlannedStartRepository(base: fixture.repository)
    let service = PlannedCooks(kitchenID: fixture.plan.kitchenID, recipeRepository: fixture.app.recipeRepository,
                               repository: plans)
    let first = PlannedCookStartDelivery(service: service, store: FilePlannedCookStartStore(url: fixture.url))
    let prompt = try fixture.componentPrompt(from: first)
    XCTAssertThrowsError(try first.resume(prompt, ratios: [fixture.ratio]))
    let attempted = try XCTUnwrap(plans.attempted)
    XCTAssertTrue(try fixture.app.cookingSessions.sessions(for: fixture.plan.requirements.selection.recipeID).isEmpty)

    let reopened = fixture.reopen()
    guard case let .started(updated) = try reopened.start(fixture.plan) else {
      XCTFail("Retry should use the component choice retained before the interruption")
      return
    }
    let linked = try XCTUnwrap(updated.sessionLinks.first)
    XCTAssertEqual(linked.id, attempted.root.id)
    XCTAssertEqual(linked.startedAt, attempted.root.startedAt)
    XCTAssertEqual(linked.startSelection, PlannedCookStartSelection(plan: fixture.plan))
    XCTAssertEqual(linked.componentWorkingRatios, [fixture.ratio])
    let evidence = try fixture.repository.operations(for: fixture.plan.id, in: fixture.plan.kitchenID)
    XCTAssertTrue(evidence.contains(where: { $0.id == attempted.operation.id }))

    _ = try reopened.start(fixture.plan)
    XCTAssertEqual(try fixture.app.cookingSessions.sessions(for: fixture.plan.requirements.selection.recipeID).count, 1)
  }

  func testResetRetiresAComponentPromptBeforeItCanSubmit() throws {
    let fixture = try ComponentFixture()
    defer { fixture.removeFiles() }
    let first = fixture.reopen()
    let prompt = try fixture.componentPrompt(from: first)

    try fixture.reopen().reset()

    XCTAssertThrowsError(try first.resume(prompt, ratios: [fixture.ratio]))
    XCTAssertEqual(try fixture.app.plannedCooks.plan(id: fixture.plan.id)?.sessionLinks, [])
    _ = try fixture.componentPrompt(from: fixture.reopen())
  }
}

private extension PlannedCookStartDeliveryTests {
  @MainActor struct ComponentFixture {
    let app: PreparedApp
    let plan: PlannedCook
    let repository: SwiftDataPlannedCookRepository
    let ratio: RecipeComponentWorkingRatio
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var url: URL { directory.appendingPathComponent("PlannedStarts.json") }

    init() throws {
      let app = try AppRuntime.testing()
      self.app = app
      let library = app.libraryModel.library
      let child = try library.create(from: RecipeDraft(title: "Stock", ingredientLines: ["water"]))
      let link = RecipeComponentLink(recipeID: child.id, revisionID: child.revision.id,
                                     quantity: .init(originalText: "Enough stock"))
      let recipe = try library.create(from: RecipeDraft(title: "Soup", components: [link]))
      plan = try app.plannedCooks.create(
        id: .init(), selection: .init(recipeID: recipe.id, revisionID: recipe.revision.id)
      )
      ratio = RecipeComponentWorkingRatio(path: [link.id], multiplier: .init(numerator: 3, denominator: 2))
      repository = SwiftDataPlannedCookRepository(modelContainer: app.modelContainer)
    }

    func reopen() -> PlannedCookStartDelivery {
      PlannedCookStartDelivery(service: app.plannedCooks, store: FilePlannedCookStartStore(url: url))
    }

    func componentPrompt(from delivery: PlannedCookStartDelivery) throws -> PlannedCookStartPrompt {
      guard case let .scales(prompt) = try delivery.start(plan) else {
        XCTFail("Planning must ask for the authored unresolved component scale")
        throw ExpectedScalePrompt()
      }
      XCTAssertEqual(prompt.requests.map(\.path), [ratio.path])
      return prompt
    }

    func removeFiles() { try? FileManager.default.removeItem(at: directory) }

    private struct ExpectedScalePrompt: Error {}
  }
}

/// Simulates a failed first shared-store write after the delivery record was saved.
@MainActor
private final class InterruptingPlannedStartRepository: PlannedCookRepository {
  let base: SwiftDataPlannedCookRepository
  private(set) var attempted: (operation: PlannedCookOperation, root: CookingSessionRootEvidence)?

  init(base: SwiftDataPlannedCookRepository) { self.base = base }

  func append(_ operation: PlannedCookOperation, in kitchenID: Kitchen.ID) throws {
    try base.append(operation, in: kitchenID)
  }

  func appendStart(
    _ operation: PlannedCookOperation, root: CookingSessionRootEvidence, in kitchenID: Kitchen.ID
  ) throws {
    attempted = (operation, root)
    throw Interrupted()
  }

  func operations(for planID: PlannedCook.ID, in kitchenID: Kitchen.ID) throws -> [PlannedCookOperation] {
    try base.operations(for: planID, in: kitchenID)
  }

  func operations(in kitchenID: Kitchen.ID) throws -> [PlannedCook.ID: [PlannedCookOperation]] {
    try base.operations(in: kitchenID)
  }

  private struct Interrupted: Error {}
}
