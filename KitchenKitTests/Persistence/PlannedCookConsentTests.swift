// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import Testing
import UndoKit

@MainActor
struct PlannedCookConsentTests {
  @Test func boughtDoesNotSatisfyARequestChangedSinceItWasShown() async throws {
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Soup", ingredientLines: ["onions"]))
    defer { fixture.removeFiles() }
    let service = PlannedCooks(
      kitchenID: fixture.kitchenID, recipeRepository: fixture.recipes,
      repository: SwiftDataPlannedCookRepository(modelContainer: fixture.container)
    )
    let recipe = try #require(try fixture.recipes.recipe(id: fixture.recipeID))
    let plan = try service.create(id: .init(), selection: .init(recipeID: recipe.id, revisionID: recipe.revision.id))
    let row = try #require(plan.ingredients.first?.id)
    let displayed = try service.change(.readiness(row, .needToBuy(.wording("one bag"))), in: plan.id)
    let request = try #require(displayed.shopping.first)
    #expect(request.outstanding == .wording("one bag"))
    let bought = PlannedCookHistoryCommand.purchase(plan.id, request: request, kind: .bought)
    let history = RecipeOrganizationHistory(repository: fixture.repository, plannedCooks: service)
    try await history.open(scope: fixture.scope, historyURL: fixture.historyURL)

    try service.change(.readiness(row, .needToBuy(.wording("three bags"))), in: plan.id)
    let result = try await history.plan(bought)
    #expect(result == .rejected)
    let changed = try #require(try service.plan(id: plan.id))
    #expect(changed.shopping.first?.outstanding == .wording("three bags"))
    #expect(changed.purchases.isEmpty)
    await history.close()
  }

  @Test(arguments: [false, true])
  func unconfirmedDeletionCannotHideANewlyProtectedPlan(linkingSession: Bool) async throws {
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Soup", ingredientLines: ["onions"]))
    defer { fixture.removeFiles() }
    let service = PlannedCooks(
      kitchenID: fixture.kitchenID, recipeRepository: fixture.recipes,
      repository: SwiftDataPlannedCookRepository(modelContainer: fixture.container)
    )
    let recipe = try #require(try fixture.recipes.recipe(id: fixture.recipeID))
    let displayed = try service.create(
      id: .init(), selection: .init(recipeID: recipe.id, revisionID: recipe.revision.id)
    )
    #expect(!displayed.deletionNeedsConfirmation)
    let deletion = PlannedCookHistoryCommand.delete(.init(plan: displayed))
    let history = RecipeOrganizationHistory(repository: fixture.repository, plannedCooks: service)
    try await history.open(scope: fixture.scope, historyURL: fixture.historyURL)

    if linkingSession {
      try service.startCooking(displayed.id)
    } else {
      let row = try #require(displayed.ingredients.first?.id)
      try service.change(.readiness(row, .needToBuy(.wording("one bag"))), in: displayed.id)
      try service.change(.purchase(row, .bought), in: displayed.id)
    }
    #expect(try service.plan(id: displayed.id)?.deletionNeedsConfirmation == true)
    #expect(try await history.plan(deletion) == .rejected)
    #expect(try service.plan(id: displayed.id)?.isDeleted == false)
    await history.close()
  }
}
