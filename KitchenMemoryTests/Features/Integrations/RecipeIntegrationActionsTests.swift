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
    let actions = RecipeIntegrationActions(model: model, fetch: { _ in
      calls += 1
      return [
        RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
          draft: RecipeDraft(title: "Loose notes"), concerns: [.missingIngredients, .missingInstructions]),
      ]
    })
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

  func testSafariAutomaticallySavesOnceAcrossRelaunchAndAppliesPreferencesToNewRequests() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let preferences = app.safariImportPreferences
    let url = try XCTUnwrap(URL(string: "https://example.com/recipe"))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = FileRecipeEditingStore(url: directory.appendingPathComponent("drafts.json"))
    let library = app.libraryModel.library
    let model = RecipeLibraryModel(library: library, samplePreferences: VolatileKitchenPreferencesStore(),
      kitchenWasCreated: false, editingStore: store)
    var fetches = 0
    let fetch: @MainActor (URL) async throws -> [RecipeImportOption] = { _ in
      fetches += 1
      return [
        RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
          draft: RecipeDraft(title: "Soup", ingredientLines: ["water"], instructionLines: ["Simmer"]), concerns: []),
      ]
    }
    let actions = RecipeIntegrationActions(model: model, safariPreferences: preferences, fetch: fetch)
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

    let reopened = RecipeLibraryModel(library: library, samplePreferences: VolatileKitchenPreferencesStore(),
      kitchenWasCreated: false, editingStore: store)
    let replay = RecipeIntegrationActions(model: reopened, safariPreferences: preferences, fetch: fetch)
    let relaunchedRetry = try await replay.importSafariURL(id: request, url: url)
    XCTAssertEqual(relaunchedRetry, initial)
    do {
      _ = try await replay.importURL(.init(id: request, url: url, automaticSave: true))
      XCTFail("The Shortcut must not rebind a retained Safari request.")
    } catch {
      XCTAssertEqual(error as? RecipeIntegrationFailure, .conflictingImport)
    }
    XCTAssertEqual(fetches, 1)
    let another = try await replay.importSafariURL(id: UUID(), url: url)
    XCTAssertNotEqual(another.result, initial.result)
    XCTAssertEqual(another.placement, .unfiled)
    XCTAssertNil(another.destinationNotice)
    XCTAssertEqual(fetches, 2)
  }

  func testSpotlightUpdatesDistinctRecipesAndDropsRemovedContent() async throws {
    let index = RecordingRecipeSpotlightIndex()
    let app = try AppRuntime.testing(.init(library: .empty, recipeSpotlightIndex: index))
    let spotlight = try XCTUnwrap(app.recipeSpotlight)
    let library = app.libraryModel.library
    let first = try library.create(from: RecipeDraft(title: "Stew", ingredientLines: ["asafoetida"]))
    let second = try library.create(from: RecipeDraft(title: "Stew", ingredientLines: ["sumac"]))
    app.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    let firstID = RecipeIntegrationReference.recipe(first.id).identifier
    let secondID = RecipeIntegrationReference.recipe(second.id).identifier
    XCTAssertEqual(index.entries[firstID]?.title, "Stew")
    XCTAssertNil(index.entries[firstID]?.summary)
    XCTAssertEqual(index.entries[firstID]?.text, "asafoetida")
    XCTAssertEqual(index.entries[secondID]?.text, "sumac")

    _ = try library.revise(recipeID: first.id, from: RecipeDraft(title: "Stew", ingredientLines: ["cumin"]))
    try library.delete(library.prepareDeletion(of: second.id))
    app.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    XCTAssertEqual(index.entries[firstID]?.text, "cumin")
    XCTAssertNil(index.entries[secondID])
    XCTAssertTrue(app.libraryModel.resetKitchen())
    app.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    XCTAssertTrue(index.entries.isEmpty)
  }

  func testIntegrationReadsRequireCurrentKitchenOwnership() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: RecipeDraft(title: "Private Soup"))
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let conflictingKitchen = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "owner-b"), name: kitchen.name)
    let criteria = RecipeFindCriteria(text: "soup")
    XCTAssertEqual(try app.recipeIntegrations.find(criteria).map(\.id), [recipe.id])

    try app.recipeRepository.save(conflictingKitchen)
    XCTAssertFalse(app.storeRefresh.perform())
    XCTAssertThrowsError(try app.recipeIntegrations.find(criteria)) {
      XCTAssertEqual($0 as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertThrowsError(try app.recipeIntegrations.open(.recipe(recipe.id))) {
      XCTAssertEqual($0 as? RecipeIntegrationFailure, .libraryUnavailable)
    }

    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    XCTAssertEqual(try app.recipeIntegrations.find(criteria).map(\.id), [recipe.id])
  }

  func testImportCannotPublishAcrossKitchenOwnerInvalidationAndRecovery() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let conflictingKitchen = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "owner-b"), name: kitchen.name)
    let started = expectation(description: "The request reached the fetch boundary")
    let response = AsyncStream<[RecipeImportOption]>.makeStream()
    defer { response.continuation.finish() }
    let actions = RecipeIntegrationActions(model: app.libraryModel,
      ownerEpoch: { app.storeRefresh.validatedOwnerEpoch }, fetch: { _ in
        started.fulfill()
        for await options in response.stream { return options }
        return []
      })
    let url = try XCTUnwrap(URL(string: "https://example.com/recipe"))
    let request = RecipeURLImportRequest(id: UUID(), url: url, automaticSave: true)
    let attempt = Task { try await actions.importURL(request) }
    await fulfillment(of: [started], timeout: 2)

    try app.recipeRepository.save(conflictingKitchen)
    XCTAssertFalse(app.storeRefresh.perform())
    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    response.continuation.yield([
      RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
        draft: RecipeDraft(title: "Soup", ingredientLines: ["water"], instructionLines: ["Simmer"]), concerns: []),
    ])
    response.continuation.finish()
    do {
      _ = try await attempt.value
      XCTFail("An import from retired ownership must not publish.")
    } catch {
      XCTAssertEqual(error as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertTrue(app.libraryModel.drafts.drafts.isEmpty)
    XCTAssertNil(app.libraryModel.drafts.importDeliveryReference(request.id))
    XCTAssertTrue(try app.libraryModel.library.load().recipes.isEmpty)
  }

  func testSpotlightRetiresOnOwnerConflictBeforeRebuildingFromValidatedKitchen() async throws {
    let index = RecordingRecipeSpotlightIndex()
    let app = try AppRuntime.testing(.init(library: .empty, recipeSpotlightIndex: index))
    let spotlight = try XCTUnwrap(app.recipeSpotlight)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let library = app.libraryModel.library
    let first = try library.create(from: RecipeDraft(title: "Owner A Soup"))
    app.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    let firstID = RecipeIntegrationReference.recipe(first.id).identifier
    XCTAssertEqual(index.entries[firstID]?.title, "Owner A Soup")

    let upsertStarted = expectation(description: "An old owner write reached Spotlight")
    index.pauseNextUpsert = upsertStarted
    defer { index.resumeUpsert() }
    _ = try library.revise(recipeID: first.id, from: RecipeDraft(title: "In-flight Soup"))
    app.reloadAfterExternalStoreChange()
    await fulfillment(of: [upsertStarted], timeout: 2)

    let queued = try library.create(from: RecipeDraft(title: "Queued Stew"))
    app.reloadAfterExternalStoreChange()
    let conflictingKitchen = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "owner-b"), name: kitchen.name)
    try app.recipeRepository.save(conflictingKitchen)
    XCTAssertFalse(app.storeRefresh.perform())
    index.resumeUpsert()
    await spotlight.finishPendingUpdates()

    XCTAssertTrue(index.entries.isEmpty)
    XCTAssertFalse(index.upsertedTitles.contains("Queued Stew"))

    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    await spotlight.finishPendingUpdates()
    let queuedID = RecipeIntegrationReference.recipe(queued.id).identifier
    XCTAssertEqual(index.entries[firstID]?.title, "In-flight Soup")
    XCTAssertEqual(index.entries[queuedID]?.title, "Queued Stew")
  }

  func testFailedStartupRetiresSpotlightBeforeTheNextValidatedLibrary() async throws {
    let index = RecordingRecipeSpotlightIndex()
    let firstApp = try AppRuntime.testing(.init(library: .empty, recipeSpotlightIndex: index))
    let spotlight = try XCTUnwrap(firstApp.recipeSpotlight)
    let first = try firstApp.libraryModel.library.create(from: RecipeDraft(title: "Former Library Soup"))
    firstApp.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    let formerRecipeID = RecipeIntegrationReference.recipe(first.id).identifier
    XCTAssertEqual(index.entries[formerRecipeID]?.title, "Former Library Soup")

    let failedInputs = AppLaunchInputs(arguments: ["--ui-testing", "--simulate-startup-failure"],
      environment: [:], infoDictionary: [:], buildEnvironment: .testing)
    let failure = await AppRuntime.prepare(inputs: failedInputs, recipeSpotlight: spotlight)
    guard case .unavailable = failure else { return XCTFail("Expected unavailable startup.") }
    await spotlight.finishPendingUpdates()
    XCTAssertTrue(index.entries.isEmpty)

    // The old graph can still receive a callback while its successor is prepared.
    firstApp.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()
    XCTAssertTrue(index.entries.isEmpty)

    let readyInputs = AppLaunchInputs(arguments: ["--ui-testing"], environment: [:],
      infoDictionary: [:], buildEnvironment: .testing)
    let ready = await AppRuntime.prepare(inputs: readyInputs, recipeSpotlight: spotlight)
    let newApp = try XCTUnwrap(ready.preparedApp)
    await spotlight.finishPendingUpdates()
    let currentRecipes = try newApp.libraryModel.library.load().recipes
    XCTAssertFalse(currentRecipes.isEmpty)
    XCTAssertEqual(Set(index.entries.keys), Set(currentRecipes.map {
      RecipeIntegrationReference.recipe($0.id).identifier
    }))
    XCTAssertNil(index.entries[formerRecipeID])
  }

  func testSpotlightWaitsForSuccessfulRetirementBeforeRebuilding() async throws {
    let index = RecordingRecipeSpotlightIndex()
    let app = try AppRuntime.testing(.init(library: .empty, recipeSpotlightIndex: index))
    let spotlight = try XCTUnwrap(app.recipeSpotlight)
    let kitchen = try XCTUnwrap(try app.recipeRepository.kitchens().first)
    let library = app.libraryModel.library
    _ = try library.create(from: RecipeDraft(title: "Soup"))
    app.reloadAfterExternalStoreChange()
    await spotlight.finishPendingUpdates()

    index.rejectsClear = true
    let conflictingKitchen = Kitchen(id: kitchen.id, ownerID: .init(rawValue: "owner-b"), name: kitchen.name)
    try app.recipeRepository.save(conflictingKitchen)
    XCTAssertFalse(app.storeRefresh.perform())
    await spotlight.finishPendingUpdates()
    try app.recipeRepository.save(kitchen)
    let newer = try library.create(from: RecipeDraft(title: "Stew"))
    await app.storeRefresh.revalidateOwner()
    XCTAssertTrue(app.storeRefresh.nativeOwnerIsAdmitted)
    await spotlight.finishPendingUpdates()
    let newerID = RecipeIntegrationReference.recipe(newer.id).identifier
    XCTAssertNil(index.entries[newerID])
    XCTAssertFalse(index.upsertedTitles.contains("Stew"))

    index.rejectsClear = false
    XCTAssertTrue(app.storeRefresh.perform())
    await spotlight.finishPendingUpdates()
    XCTAssertEqual(index.entries[newerID]?.title, "Stew")
  }
}

@MainActor
private final class RecordingRecipeSpotlightIndex: RecipeSpotlightIndexing {
  private(set) var entries: [String: RecipeSpotlightEntry] = [:]
  private(set) var upsertedTitles: [String] = []
  var rejectsClear = false
  var pauseNextUpsert: XCTestExpectation?
  private var suspendedUpsert: CheckedContinuation<Void, Never>?

  func clear() async throws {
    if rejectsClear { throw CocoaError(.fileWriteUnknown) }
    entries = [:]
  }
  func remove(_ ids: [String]) async throws {
    for id in ids { entries.removeValue(forKey: id) }
  }
  func upsert(_ entries: [RecipeSpotlightEntry]) async throws {
    if let started = pauseNextUpsert {
      pauseNextUpsert = nil
      await withCheckedContinuation { continuation in
        suspendedUpsert = continuation
        started.fulfill()
      }
    }
    upsertedTitles += entries.map(\.title)
    for entry in entries { self.entries[entry.id] = entry }
  }

  func resumeUpsert() {
    pauseNextUpsert = nil
    suspendedUpsert?.resume()
    suspendedUpsert = nil
  }
}
