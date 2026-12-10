// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import CoreData
import XCTest

@MainActor
final class WaitingComponentStartDeliveryTests: XCTestCase {
  func testWaitingStartPreservesChoicesAcrossRelaunchAndAllowsAnotherCookToFinish() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let model = fixture.loadPresentation()
    XCTAssertTrue(model.start(from: fixture.other))
    let unrelated = try XCTUnwrap(model.currentSession)
    let step = try XCTUnwrap(unrelated.snapshot.instructionSections.first?.steps.first?.id)
    let startedAt = Date(timeIntervalSince1970: 1_000)
    let ratio = RationalQuantity(numerator: 3, denominator: 2)
    let waiting = fixture.makeStart(ratio: ratio, at: startedAt)
    XCTAssertFalse(model.submitCommand { waiting })
    XCTAssertNil(try fixture.cooking.session(id: waiting.sessionID))
    XCTAssertTrue(model.pendingCommands.isEmpty)

    let relaunched = fixture.loadPresentation()
    XCTAssertEqual(relaunched.currentSessionID, unrelated.id)
    XCTAssertTrue(relaunched.setInstruction(step, to: .completed))
    XCTAssertTrue(relaunched.stopCurrentSession())
    XCTAssertTrue(relaunched.finishCurrentSession())
    guard case let .session(finished)? = try fixture.cooking.session(id: unrelated.id) else {
      return XCTFail("The unrelated cook must remain readable")
    }
    XCTAssertEqual(finished.lifecycle, .finished)
    XCTAssertEqual(finished.instructionProgress(for: step), .completed)
    XCTAssertTrue(relaunched.start(from: fixture.other))

    try fixture.receiveComponent()
    relaunched.reloadAfterExternalStoreChange()
    XCTAssertNil(try fixture.cooking.session(id: waiting.sessionID))
    XCTAssertTrue(relaunched.start(from: fixture.parent))
    let accepted = try XCTUnwrap(relaunched.currentSession)
    XCTAssertEqual(accepted.id, waiting.sessionID)
    XCTAssertEqual(accepted.startedAt, startedAt)
    XCTAssertEqual(accepted.snapshot.components.map(\.relativeScale), [ratio])
    let evidence = try XCTUnwrap(fixture.evidence.evidence(id: waiting.sessionID))
    XCTAssertEqual(evidence.roots.map(\.recipeRevisionID), [fixture.parent.revision.id])
    XCTAssertEqual(try fixture.cooking.sessions(for: fixture.parent.id).count, 1)
  }

  func testWaitingStartSurvivesRelaunchWhileItsScaleChooserIsOpen() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let model = fixture.loadPresentation()
    XCTAssertFalse(model.start(from: fixture.parent))
    let waiting = try XCTUnwrap(model.delivery.waitingComponentStarts.first)
    let ratio = RecipeComponentWorkingRatio(path: [fixture.link.id], multiplier: .init(numerator: 2))
    try fixture.receiveComponent()

    model.retryCurrentIssue()

    XCTAssertEqual(model.componentStart?.command, waiting)
    XCTAssertTrue(model.pendingCommands.isEmpty)
    let reopened = fixture.loadPresentation()
    XCTAssertEqual(reopened.issue, .waitingComponentStart(waiting.sessionID))
    XCTAssertNil(try fixture.cooking.session(id: waiting.sessionID))
    reopened.retryCurrentIssue()
    let prompt = try XCTUnwrap(reopened.componentStart)
    XCTAssertEqual(prompt.command, waiting)

    reopened.startWithComponentScales(prompt, scales: [ratio])

    let evidence = try XCTUnwrap(fixture.evidence.evidence(id: waiting.sessionID))
    let root = try XCTUnwrap(evidence.roots.first)
    guard case let .start(_, _, revisionID, time, _) = waiting else {
      XCTFail("Expected a retained Start")
      return
    }
    XCTAssertEqual(root.recipeRevisionID, revisionID)
    XCTAssertEqual(root.startedAt, time)
    XCTAssertEqual(reopened.currentSession?.snapshot.componentWorkingRatios, [ratio])
    XCTAssertTrue(reopened.delivery.waitingComponentStarts.isEmpty)
    XCTAssertTrue(reopened.pendingCommands.isEmpty)
    XCTAssertNil(fixture.loadPresentation().issue)
    XCTAssertEqual(evidence.roots.count, 1)
  }

  func testNotNowKeepsTheParkedChooserAndCancelWithdrawsIt() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let model = fixture.loadPresentation()
    XCTAssertFalse(model.start(from: fixture.parent))
    try fixture.receiveComponent()
    model.retryCurrentIssue()
    let waiting = try XCTUnwrap(model.componentStart?.command)

    model.componentStart = nil
    let reopened = fixture.loadPresentation()
    reopened.retryCurrentIssue()
    let prompt = try XCTUnwrap(reopened.componentStart)
    XCTAssertEqual(prompt.command, waiting)
    reopened.cancelComponentStart(prompt)
    reopened.startWithComponentScales(prompt, scales: [.init(path: [fixture.link.id], multiplier: .init(numerator: 2))])

    XCTAssertNil(fixture.loadPresentation().issue)
    XCTAssertNil(try fixture.cooking.session(id: waiting.sessionID))
    XCTAssertFalse(reopened.start(from: fixture.parent))
    XCTAssertNotEqual(reopened.componentStart?.command.sessionID, waiting.sessionID)
  }

  func testExplicitRetryRetiresWaitingStartEvenWhenNavigationIsVetoed() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let waiting = fixture.makeStart(ratio: .init(numerator: 2), at: Date(timeIntervalSince1970: 1_000))
    XCTAssertFalse(fixture.loadPresentation().submitCommand { waiting })

    let navigation = RecipeLibraryNavigation()
    let destination = RecipeLibraryNavigation.Destination.editor(UUID())
    XCTAssertTrue(navigation.move(to: destination))
    navigation.prepareToLeaveEditor = { false }
    let reopened = fixture.loadPresentation(navigation: navigation)
    XCTAssertEqual(reopened.issue, .waitingComponentStart(waiting.sessionID))
    try fixture.receiveComponent()

    reopened.retryCurrentIssue()

    XCTAssertEqual(navigation.destination, destination)
    XCTAssertTrue(reopened.delivery.waitingComponentStarts.isEmpty)
    XCTAssertTrue(reopened.pendingCommands.isEmpty)
    XCTAssertNil(fixture.loadPresentation().issue)
    reopened.retryCurrentIssue()
    XCTAssertEqual(try fixture.evidence.evidence(id: waiting.sessionID)?.roots.count, 1)
  }

  func testResetRetiresDirectStartScalePrompt() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    try fixture.receiveComponent()
    let model = fixture.loadPresentation()
    XCTAssertFalse(model.start(from: fixture.parent))
    let prompt = try XCTUnwrap(model.componentStart)

    model.resetAfterKitchenReset()
    model.startWithComponentScales(prompt, scales: [.init(path: [fixture.link.id], multiplier: .init(numerator: 2))])

    XCTAssertNil(try fixture.cooking.session(id: prompt.command.sessionID))
    XCTAssertTrue(model.pendingCommands.isEmpty)
  }

  func testUncertainStartWriteRemainsOrderedAcrossRelaunch() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let service = NavigationRetryService(base: fixture.cooking)
    let model = fixture.loadPresentation(service: service)
    XCTAssertFalse(model.start(from: fixture.parent))
    try fixture.receiveComponent()
    model.retryCurrentIssue()
    let prompt = try XCTUnwrap(model.componentStart)

    let ratio = RecipeComponentWorkingRatio(path: [fixture.link.id], multiplier: .init(numerator: 2))
    service.refusesStart = true
    model.startWithComponentScales(prompt, scales: [ratio])
    let command = try XCTUnwrap(model.pendingCommands.first)
    XCTAssertEqual(command.sessionID, prompt.command.sessionID)
    XCTAssertTrue(model.delivery.waitingComponentStarts.isEmpty)

    let reopened = fixture.loadPresentation(service: service)
    XCTAssertEqual(reopened.pendingCommands, [command])
    XCTAssertTrue(reopened.delivery.waitingComponentStarts.isEmpty)
    XCTAssertFalse(reopened.start(from: fixture.other))
    XCTAssertEqual(reopened.pendingCommands, [command])

    service.refusesStart = false
    reopened.retryCurrentIssue()
    XCTAssertTrue(reopened.pendingCommands.isEmpty)
    XCTAssertEqual(reopened.currentSessionID, command.sessionID)
    XCTAssertEqual(reopened.currentSession?.snapshot.componentWorkingRatios, [ratio])
    XCTAssertEqual(try fixture.evidence.evidence(id: command.sessionID)?.roots.count, 1)
  }

  func testDeletedParentRemainsCancelableAndCannotBlockAnotherCookAfterRetry() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let model = fixture.loadPresentation()
    XCTAssertTrue(model.start(from: fixture.other))
    let unrelated = try XCTUnwrap(model.currentSessionID)
    let waiting = fixture.makeStart(ratio: .init(numerator: 2), at: Date(timeIntervalSince1970: 1_000))
    XCTAssertFalse(model.submitCommand { waiting })
    model.dismissIssuePresentation()
    try fixture.recipes.delete(.init(kitchenID: fixture.parent.recipe.kitchenID, recipeID: fixture.parent.id))
    let reopened = fixture.loadPresentation()

    reopened.retryCurrentIssue()

    XCTAssertEqual(reopened.issue, .waitingComponentStart(waiting.sessionID))
    XCTAssertTrue(reopened.pendingCommands.isEmpty)
    XCTAssertEqual(reopened.currentSessionID, unrelated)
    XCTAssertTrue(reopened.finishCurrentSession())
    let afterFinishing = fixture.loadPresentation()
    XCTAssertEqual(afterFinishing.issue, .waitingComponentStart(waiting.sessionID))
    afterFinishing.cancelCurrentIssue()
    XCTAssertTrue(fixture.loadPresentation().delivery.waitingComponentStarts.isEmpty)
    XCTAssertNil(try fixture.cooking.session(id: waiting.sessionID))
  }

  func testNotNowKeepsTheWaitingStartAndCancelWithdrawsItAcrossRelaunch() throws {
    let defaults = try makeTestUserDefaults(suiteNamePrefix: #function).defaults
    let fixture = try Fixture(defaults: defaults)
    let model = fixture.loadPresentation()
    let waiting = fixture.makeStart(ratio: .init(numerator: 2), at: Date(timeIntervalSince1970: 1_000))
    XCTAssertFalse(model.submitCommand { waiting })
    XCTAssertEqual(model.issue, .waitingComponentStart(waiting.sessionID))
    model.dismissIssuePresentation()
    XCTAssertFalse(model.isShowingIssue)

    let relaunched = fixture.loadPresentation()
    XCTAssertEqual(relaunched.issue, .waitingComponentStart(waiting.sessionID))
    XCTAssertTrue(relaunched.isShowingIssue)
    relaunched.cancelCurrentIssue()

    try fixture.receiveComponent()
    let afterCancel = fixture.loadPresentation()
    XCTAssertNil(afterCancel.issue)
    XCTAssertFalse(afterCancel.start(from: fixture.parent))
    let prompt = try XCTUnwrap(afterCancel.componentStart)
    XCTAssertNotEqual(prompt.command.sessionID, waiting.sessionID)
    XCTAssertTrue(try fixture.cooking.sessions(for: fixture.parent.id).isEmpty)
  }
}

private extension WaitingComponentStartDeliveryTests {
  @MainActor struct Fixture {
    let defaults: UserDefaults
    let recipes: CoreDataRecipeRepository
    let evidence = InMemoryCookingSessionRepository()
    let cooking: CookingSessions
    let child: StoredRecipe
    let parent: StoredRecipe
    let other: StoredRecipe
    let link: RecipeComponentLink

    init(defaults: UserDefaults) throws {
      self.defaults = defaults
      let kitchen = Kitchen(name: "Test Kitchen")
      let container = try KitchenMemorySchema.makeContainer(inMemory: true)
      recipes = CoreDataRecipeRepository(modelContainer: container)
      cooking = CookingSessions(kitchenID: kitchen.id, recipeRepository: recipes, sessionRepository: evidence)
      child = Self.recipe("Stock", in: kitchen)
      link = RecipeComponentLink(recipeID: child.id, revisionID: child.revision.id,
        quantity: .init(originalText: "Enough stock"))
      parent = Self.recipe("Soup", in: kitchen, components: [link])
      other = Self.recipe("Salad", in: kitchen, instructions: [.init(steps: [.init(text: "Prepare")])])
      try recipes.create(kitchen, with: [child, other])
      try recipes.save(recipe: parent.recipe, revision: parent.revision)
      // Simulate a partial replica in a disposable store without importing managed classes.
      let syncContext = container.viewContext
      let revisionID = child.revision.id.rawValue
      let request = NSFetchRequest<NSManagedObject>(entityName: "RecipeRevisionRecord")
      request.predicate = NSPredicate(format: "id == %@", revisionID as NSUUID)
      let missingPayload = try XCTUnwrap(syncContext.fetch(request).first)
      syncContext.delete(missingPayload)
      try syncContext.save()
    }

    func loadPresentation(
      navigation: RecipeLibraryNavigation = RecipeLibraryNavigation(),
      service: (any CookingSessionServing)? = nil
    ) -> CookingSessionPresentationModel {
      let model = CookingSessionPresentationModel(sessions: service ?? cooking,
        store: DefaultsCookingSessionPresentationStore(defaults: defaults), navigation: navigation)
      model.loadIfNeeded()
      return model
    }

    func makeStart(ratio: RationalQuantity, at startedAt: Date) -> PendingCookingSessionCommand {
      .start(sessionID: .init(), recipeID: parent.id, revisionID: parent.revision.id, startedAt: startedAt,
        workingRatios: [.init(path: [link.id], multiplier: ratio)])
    }

    func receiveComponent() throws {
      try recipes.save(recipe: child.recipe, revision: child.revision)
    }

    private static func recipe(_ title: String, in kitchen: Kitchen, components: [RecipeComponentLink] = [],
                               instructions: [InstructionSection] = []) -> StoredRecipe {
      let id = Recipe.ID()
      let revision = RecipeRevision(recipeID: id, revisionNumber: 1, title: title,
        instructionSections: instructions, components: components)
      return StoredRecipe(recipe: Recipe(id: id, kitchenID: kitchen.id, currentRevisionID: revision.id),
        revision: revision)
    }
  }
}
