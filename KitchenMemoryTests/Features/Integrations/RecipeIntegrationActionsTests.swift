// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

@testable import KitchenMemory
import AppIntents
import Foundation
import KitchenKit
import XCTest

@MainActor
final class RecipeIntegrationActionsTests: XCTestCase {
  func testFindIgnoresHiddenUISettingsAndNeverReturnsPrivateDrafts() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let model = app.libraryModel
    let first = try model.library.create(from: RecipeDraft(title: "Coriander Soup"))
    _ = try model.library.create(from: RecipeDraft(title: "Coriander Rice"))
    let draft = try XCTUnwrap(model.drafts.begin())
    var edited = draft.session
    edited.title = "Coriander Private Draft"
    draft.updateRecipeDetails(from: edited)

    let organization = try XCTUnwrap(model.organization)
    _ = try XCTUnwrap(organization.snapshot)
    organization.preferences.foldersEnabled = false
    organization.preferences.tagsEnabled = false
    organization.perform { try $0.prepare(tag: .create(id: Tag.ID(), name: "Favorites")) }
    let tag = try XCTUnwrap(organization.snapshot?.tags.tags.first)
    organization.perform { try $0.classify([first.id], tagID: tag.id, adding: true) }

    let actions = RecipeIntegrationActions(model: model)
    XCTAssertEqual(try actions.find(.init(text: "coriander", tags: [tag.id])).map(\.id), [first.id])
    XCTAssertEqual(try actions.find(.init(text: "coriander")).count, 2)
    XCTAssertThrowsError(try actions.find(.init(text: "", tags: [Tag.ID()])))
  }

  func testOpenVetoKeepsDraftAndSelectionThenReopensByIdentity() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let model = app.libraryModel
    let first = try model.library.create(from: RecipeDraft(title: "Soup"))
    let second = try model.library.create(from: RecipeDraft(title: "Soup"))
    model.loadIfNeeded()
    XCTAssertTrue(model.selectRecipeForReading(first.id))
    model.beginEditing()
    let editor = try XCTUnwrap(model.editor)
    editor.confirmsDiscard = true

    let actions = RecipeIntegrationActions(model: model)
    XCTAssertThrowsError(try actions.open(.recipe(second.id))) {
      XCTAssertEqual($0 as? RecipeIntegrationFailure, .draftVeto)
    }
    XCTAssertEqual(model.editor?.id, editor.id)
    XCTAssertEqual(model.selectedRecipeID, first.id)
    editor.confirmsDiscard = false
    try actions.open(.recipe(second.id))
    XCTAssertEqual(model.selectedRecipeID, second.id)
    XCTAssertTrue(model.drafts.drafts.contains { $0.id == editor.id })
  }

  func testStartupFailureIsNotAnEmptyLibraryAndPreparationIsShared() async throws {
    var attempts = 0
    let runtime = RecipeIntegrationRuntime()
    let startup = AppStartupCoordinator(prepareApplication: {
      attempts += 1
      return .unavailable
    }, recordMilestone: { _ in })
    runtime.startup = startup
    for _ in 0..<2 {
      do {
        _ = try await runtime.actions()
        XCTFail("An unavailable library must not answer Find.")
      } catch {
        XCTAssertEqual(error as? RecipeIntegrationFailure, .libraryUnavailable)
      }
    }
    XCTAssertEqual(attempts, 1)
  }

  func testEntityResolutionDoesNotReadPrivateDataAndActionsRequireLocalUnlock() async throws {
    XCTAssertEqual(FindKitchenRecipesIntent.authenticationPolicy, .requiresLocalDeviceAuthentication)
    XCTAssertEqual(OpenKitchenRecipeIntent.authenticationPolicy, .requiresLocalDeviceAuthentication)
    XCTAssertEqual(ImportKitchenRecipeURLIntent.authenticationPolicy, .requiresLocalDeviceAuthentication)
    let query = KitchenRecipeReferenceQuery()
    let identifier = RecipeIntegrationReference.recipe(Recipe.ID()).identifier
    let references = try await query.entities(for: [identifier, "invalid"])
    XCTAssertEqual(references.map(\.id), [identifier])
    XCTAssertNil(references.first?.title)
    let suggestions = try await query.suggestedEntities()
    XCTAssertTrue(suggestions.isEmpty)
  }

  func testImportRetryPreservesCandidateAndIncompleteAutomaticRequestRequiresReview() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let model = app.libraryModel
    let url = try XCTUnwrap(URL(string: "https://example.com/recipe"))
    var calls = 0
    let actions = RecipeIntegrationActions(model: model) { _ in
      calls += 1
      return [
        RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
          draft: RecipeDraft(title: "Loose notes"), concerns: [.missingIngredients, .missingInstructions]),
      ]
    }
    let request = RecipeURLImportRequest(id: UUID(), url: url, automaticSave: true)
    let first = try await actions.importURL(request)
    let retry = try await actions.importURL(request)
    XCTAssertEqual(first, .review(.imported(request.id)))
    XCTAssertEqual(retry, first)
    XCTAssertEqual(calls, 1)
    XCTAssertEqual(model.drafts.drafts.count, 1)
    XCTAssertTrue(try model.library.load().recipes.isEmpty)
    try actions.open(.imported(request.id))
    XCTAssertEqual(model.editor?.isImportCandidate, true)
  }

  func testSafariAutomaticallySavesOnceAndUsesPreferenceChangesOnlyForNewRequests() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let preferences = app.safariImportPreferences
    let url = try XCTUnwrap(URL(string: "https://example.com/recipe"))
    var fetches = 0
    let actions = RecipeIntegrationActions(model: app.libraryModel, safariPreferences: preferences) { _ in
      fetches += 1
      return [
        RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
          draft: RecipeDraft(title: "Soup", ingredientLines: ["water"], instructionLines: ["Simmer"]), concerns: []),
      ]
    }
    let request = UUID()
    let initial = try await actions.importSafariURL(id: request, url: url)
    guard case .saved = initial.result, case let .folder(folder)? = initial.placement else {
      XCTFail("Expected a save into the first needed folder.")
      return
    }
    XCTAssertEqual(preferences.safariImportPreference, .folder(folder))
    preferences.safariImportPreference = .unfiled
    let retry = try await actions.importSafariURL(id: request, url: url)
    XCTAssertEqual(retry, initial)
    XCTAssertEqual(fetches, 1)
    let another = try await actions.importSafariURL(id: UUID(), url: url)
    XCTAssertNotEqual(another.result, initial.result)
    XCTAssertEqual(another.placement, .unfiled)
    XCTAssertNil(another.destinationNotice)
    XCTAssertEqual(fetches, 2)
  }

  func testSpotlightUpdatesDistinctRecipesAndDropsRemovedContent() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let library = app.libraryModel.library
    let first = try library.create(from: RecipeDraft(title: "Stew", ingredientLines: ["asafoetida"]))
    let second = try library.create(from: RecipeDraft(title: "Stew", ingredientLines: ["sumac"]))
    let index = RecordingRecipeSpotlightIndex()
    let spotlight = RecipeSpotlight(index: index)
    spotlight.submit(try library.load().recipes)
    await spotlight.finishPendingUpdates()
    let firstID = RecipeIntegrationReference.recipe(first.id).identifier
    let secondID = RecipeIntegrationReference.recipe(second.id).identifier
    XCTAssertEqual(index.entries[firstID]?.title, "Stew")
    XCTAssertNil(index.entries[firstID]?.summary)
    XCTAssertEqual(index.entries[firstID]?.text, "asafoetida")
    XCTAssertEqual(index.entries[secondID]?.text, "sumac")

    _ = try library.revise(recipeID: first.id, from: RecipeDraft(title: "Stew", ingredientLines: ["cumin"]))
    try library.delete(library.prepareDeletion(of: second.id))
    spotlight.submit(try library.load().recipes)
    await spotlight.finishPendingUpdates()
    XCTAssertEqual(index.entries[firstID]?.text, "cumin")
    XCTAssertNil(index.entries[secondID])
    spotlight.submit([])
    await spotlight.finishPendingUpdates()
    XCTAssertTrue(index.entries.isEmpty)
  }
}

@MainActor
private final class RecordingRecipeSpotlightIndex: RecipeSpotlightIndexing {
  private(set) var entries: [String: RecipeSpotlightEntry] = [:]
  func clear() async throws { entries = [:] }
  func remove(_ ids: [String]) async throws {
    for id in ids { entries.removeValue(forKey: id) }
  }
  func upsert(_ entries: [RecipeSpotlightEntry]) async throws {
    for entry in entries { self.entries[entry.id] = entry }
  }
}
