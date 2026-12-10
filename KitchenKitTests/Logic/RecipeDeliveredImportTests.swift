// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenKit
import XCTest

@MainActor
final class RecipeDeliveredImportTests: XCTestCase {
  func testReviewIdentitySurvivesDiscardAndRelaunchButNewRequestCanStageTheSameCandidate() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let request = UUID()
    let first = RecipeDrafts(library: fixture.library, store: fixture.store)
    let retained = try first.retainDeliveredImport(id: request, fingerprint: "first", options: [option, option])
    let draftID = try XCTUnwrap(retained.draftIDs.first)
    XCTAssertEqual(retained.draftIDs, [draftID])
    XCTAssertTrue(first.discard(draftID))

    let reopened = RecipeDrafts(library: fixture.library, store: fixture.store)
    let retry = try reopened.retainDeliveredImport(id: request, fingerprint: "first", options: [option])
    XCTAssertEqual(retry.draftIDs, [draftID])
    XCTAssertTrue(reopened.drafts.isEmpty)
    XCTAssertThrowsError(try reopened.deliveredImport(id: request, fingerprint: "different"))
    let new = try reopened.retainDeliveredImport(id: UUID(), fingerprint: "first", options: [option])
    XCTAssertNotEqual(new.draftIDs, retry.draftIDs)
    XCTAssertEqual(reopened.drafts.count, 1)
    XCTAssertTrue(try fixture.library.load().recipes.isEmpty)
  }

  func testAutomaticPublicationReusesAStableRecipeAcrossRetryAndRelaunch() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let request = UUID()
    let first = RecipeDrafts(library: fixture.library, store: fixture.store)
    _ = try first.retainDeliveredImport(id: request, fingerprint: "automatic", options: [complete])
    let recipeID = try XCTUnwrap(first.publishDeliveredImport(id: request, fingerprint: "automatic"))
    XCTAssertTrue(first.drafts.isEmpty)

    let reopened = RecipeDrafts(library: fixture.library, store: fixture.store)
    let retry = try reopened.publishDeliveredImport(id: request, fingerprint: "automatic")
    XCTAssertEqual(retry, recipeID)
    XCTAssertEqual(try fixture.library.load().recipes.map(\.id), [recipeID])
  }

  func testSuggestedImportFolderIsCreatedOnlyWithEligibleSaveAndRetriedByIdentity() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let drafts = RecipeDrafts(library: fixture.library, store: fixture.store)
    let destination = RecipeImportDestination.suggestedFolder("Imported from Safari")
    let incomplete = UUID()
    _ = try drafts.retainDeliveredImport(id: incomplete, fingerprint: "incomplete", options: [option])
    XCTAssertNil(try drafts.publishDeliveredImport(id: incomplete, fingerprint: "incomplete", destination: destination))
    XCTAssertTrue(try fixture.organization.load(in: fixture.kitchenID).folders.folders.isEmpty)

    let request = UUID()
    _ = try drafts.retainDeliveredImport(id: request, fingerprint: "complete", options: [complete])
    let saved = try XCTUnwrap(drafts.publishDeliveredImport(
      id: request, fingerprint: "complete", destination: destination))
    let folders = try fixture.organization.load(in: fixture.kitchenID).folders
    let created = try XCTUnwrap(folders.folders.first)
    XCTAssertEqual(folders.folders.map(\.name), ["Imported from Safari"])
    XCTAssertEqual(folders.primaryFolder(for: saved), created.id)
    let reopened = RecipeDrafts(library: fixture.library, store: fixture.store)
    XCTAssertEqual(try reopened.publishDeliveredImport(id: request, fingerprint: "complete",
      destination: .suggestedFolder("Another name")), saved)
    XCTAssertEqual(reopened.importDeliveryReference(request)?.placement, .folder(created.id))
    XCTAssertEqual(reopened.importDeliveryReference(request)?.usedSuggestedFolder, true)
    XCTAssertEqual(try fixture.organization.load(in: fixture.kitchenID).folders.folders.map(\.id), [created.id])
  }

  func testConfiguredFolderFollowsRenameAndMergeThenFallsBackToUnfiledAfterDeletion() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let chosen = Folder.ID()
    let survivor = Folder.ID()
    for (id, name) in [(chosen, "Incoming"), (survivor, "Inbox")] {
      try fixture.updateOrganization(.create(id: id, name: name, parentID: nil))
    }
    try fixture.updateOrganization(.rename(id: chosen, name: "New Recipes"))
    let drafts = RecipeDrafts(library: fixture.library, store: fixture.store)
    let renamed = try save(drafts, to: chosen)
    XCTAssertEqual(try fixture.folders().primaryFolder(for: renamed), chosen)
    XCTAssertEqual(fixture.library.currentImportPlacement(.folder(chosen)), .folder(chosen))

    try fixture.updateOrganization(.merge(ids: [chosen, survivor], survivorID: survivor, name: "Inbox"))
    let merged = try save(drafts, to: chosen)
    XCTAssertEqual(try fixture.folders().primaryFolder(for: renamed), survivor)
    XCTAssertEqual(try fixture.folders().primaryFolder(for: merged), survivor)
    XCTAssertEqual(fixture.library.currentImportPlacement(.folder(chosen)), .folder(survivor))

    try fixture.updateOrganization(.delete(id: survivor))
    let request = UUID()
    let unfiled = try save(drafts, to: chosen, request: request)
    XCTAssertNil(try fixture.folders().primaryFolder(for: unfiled))
    XCTAssertEqual(drafts.importDeliveryReference(request)?.placement, .destinationUnavailable)
    XCTAssertEqual(fixture.library.currentImportPlacement(.folder(chosen)), .destinationUnavailable)
    XCTAssertEqual(fixture.library.currentImportPlacement(.unfiled), .unfiled)
    XCTAssertNil(fixture.library.currentImportPlacement(nil))
    let reopened = RecipeDrafts(library: fixture.library, store: fixture.store)
    XCTAssertEqual(try reopened.publishDeliveredImport(id: request, fingerprint: "selected-folder",
      destination: .unfiled), unfiled)
    XCTAssertEqual(reopened.importDeliveryReference(request)?.placement, .destinationUnavailable)
    XCTAssertEqual(Set(try fixture.library.load().recipes.map(\.id)), [renamed, merged, unfiled])
  }

  func testSuggestedDestinationReusesOnlyTheCollatingRootAndUnfiledPreparesNoCommand() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let parent = Folder.ID()
    let nested = Folder.ID()
    let root = Folder.ID()
    try fixture.updateOrganization(.create(id: parent, name: "Archive", parentID: nil))
    try fixture.updateOrganization(.create(id: nested, name: "Imported from Safari", parentID: parent))
    try fixture.updateOrganization(.create(id: root, name: "imported from safari", parentID: nil))
    let drafts = RecipeDrafts(library: fixture.library, store: fixture.store)

    let command = try fixture.library.prepareSave(from: complete.draft, original: nil, observedSelectionIDs: [])
    let projected = try fixture.organization.load(in: fixture.kitchenID)
    let (batch, placement) = try projected.prepareImport(.unfiled, for: command)
    XCTAssertNil(batch)
    XCTAssertEqual(placement, .unfiled)
    XCTAssertNil(try fixture.folders().primaryFolder(for: command.recipe.id))
    XCTAssertTrue(try fixture.library.load().recipes.isEmpty)

    let request = UUID()
    _ = try drafts.retainDeliveredImport(id: request, fingerprint: "suggested-root", options: [complete])
    let saved = try XCTUnwrap(drafts.publishDeliveredImport(id: request, fingerprint: "suggested-root",
      destination: .suggestedFolder("Imported from Safari")))
    XCTAssertEqual(drafts.importDeliveryReference(request)?.placement, .folder(root))
    XCTAssertEqual(try fixture.folders().primaryFolder(for: saved), root)
    XCTAssertEqual(Set(try fixture.folders().folders.map(\.id)), [parent, nested, root])
  }

  func testInvalidDeliveryEvidenceIsNotOverwrittenByOrdinaryDraftWrites() throws {
    let fixture = try makeFixture()
    let directory = fixture.store.url.deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let bytes = Data(#"{"version":1,"drafts":[],"deliveries":[{}]}"#.utf8)
    try bytes.write(to: fixture.store.url)

    let drafts = RecipeDrafts(library: fixture.library, store: fixture.store)
    XCTAssertFalse(drafts.storageIsAvailable)
    XCTAssertThrowsError(try fixture.store.save([]))
    XCTAssertEqual(try Data(contentsOf: fixture.store.url), bytes)
    XCTAssertTrue(drafts.purge())
    XCTAssertTrue(try fixture.store.load().isEmpty)
  }

  func testFailedCandidateAndPublicationWritesLeaveOneRecoverableRequest() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let request = UUID()
    let store = InterruptibleAuthoringStore(base: fixture.store)
    let drafts = RecipeDrafts(library: fixture.library, store: store)
    store.interruption = .anyWrite
    XCTAssertThrowsError(try drafts.retainDeliveredImport(id: request, fingerprint: "a", options: [complete]))
    XCTAssertNil(drafts.importDeliveryReference(request))
    XCTAssertTrue(drafts.drafts.isEmpty)
    store.interruption = nil
    let receipt = try drafts.retainDeliveredImport(id: request, fingerprint: "a", options: [complete])
    store.interruption = .anyWrite
    XCTAssertThrowsError(try drafts.publishDeliveredImport(id: request, fingerprint: "a"))
    XCTAssertEqual(drafts.importDeliveryReference(request)?.draftIDs, receipt.draftIDs)
    XCTAssertNil(drafts.importDeliveryReference(request)?.recipeID)
    XCTAssertTrue(try XCTUnwrap(drafts.drafts.first).isImportCandidate)
    XCTAssertTrue(try fixture.library.load().recipes.isEmpty)

    store.interruption = .cleanup
    let id = try XCTUnwrap(drafts.publishDeliveredImport(id: request, fingerprint: "a"))
    let reopened = RecipeDrafts(library: fixture.library, store: store)
    XCTAssertEqual(reopened.drafts.first?.pendingSave?.recipe.id, id)
    store.interruption = .anyWrite
    XCTAssertThrowsError(try reopened.publishDeliveredImport(id: request, fingerprint: "a"))
    store.interruption = nil
    XCTAssertEqual(try reopened.publishDeliveredImport(id: request, fingerprint: "a"), id)
    XCTAssertTrue(reopened.drafts.isEmpty)
    XCTAssertEqual(try fixture.library.load().recipes.map(\.id), [id])
  }

  func testSourceConcernsAndUnreadableStorageWithholdAutomaticPublication() throws {
    let fixture = try makeFixture()
    defer { try? FileManager.default.removeItem(at: fixture.store.url.deletingLastPathComponent()) }
    let request = UUID()
    let drafts = RecipeDrafts(library: fixture.library, store: fixture.store)
    let flagged = RecipeImportOption(id: complete.id, draft: complete.draft, concerns: [.missingTitle])
    _ = try drafts.retainDeliveredImport(id: request, fingerprint: "a", options: [flagged])
    XCTAssertNil(try drafts.publishDeliveredImport(id: request, fingerprint: "a"))
    XCTAssertTrue(try XCTUnwrap(drafts.drafts.first).isImportCandidate)
    for concern in [RecipeImportConcern.missingIngredients, .missingInstructions] {
      let another = UUID()
      let option = RecipeImportOption(id: complete.id, draft: complete.draft, concerns: [concern])
      _ = try drafts.retainDeliveredImport(id: another, fingerprint: "b", options: [option])
      XCTAssertNil(try drafts.publishDeliveredImport(id: another, fingerprint: "b"))
    }
    try Data("unreadable".utf8).write(to: fixture.store.url)
    let unreadable = RecipeDrafts(library: fixture.library, store: fixture.store)
    XCTAssertNil(unreadable.importDeliveryReference(request))
    XCTAssertThrowsError(try unreadable.publishDeliveredImport(id: request, fingerprint: "a"))
    XCTAssertTrue(try fixture.library.load().recipes.isEmpty)
  }

  private var complete: RecipeImportOption {
    RecipeImportOption(id: option.id,
      draft: RecipeDraft(title: "Soup", ingredientLines: ["water"], instructionLines: ["Simmer"]),
      concerns: [])
  }

  private var option: RecipeImportOption {
    RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0), draft: RecipeDraft(title: "Soup"), concerns: [])
  }

  private func save(_ drafts: RecipeDrafts, to id: Folder.ID, request: UUID = UUID()) throws -> Recipe.ID {
    _ = try drafts.retainDeliveredImport(id: request, fingerprint: "selected-folder", options: [complete])
    return try XCTUnwrap(drafts.publishDeliveredImport(
      id: request, fingerprint: "selected-folder", destination: .folder(id)))
  }

  private func makeFixture() throws -> DeliveredImportFixture {
    let container = try KitchenMemorySchema.makeContainer(inMemory: true)
    let repository = SwiftDataRecipeRepository(modelContainer: container)
    let organization = SwiftDataRecipeOrganizationRepository(modelContainer: container)
    let kitchen = Kitchen(name: "Home")
    try repository.save(kitchen)
    let library = RecipeLibrary(kitchenID: kitchen.id, repository: repository, samples: DeliveredImportSamples(),
      importer: RecipeImportService(), organizationRepository: organization,
      sampleFolderName: "Sample Pack", sampleTagName: "samples")
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    return DeliveredImportFixture(library: library,
      store: FileRecipeEditingStore(url: directory.appendingPathComponent("drafts.json")),
      kitchenID: kitchen.id, organization: organization)
  }
}

@MainActor
private struct DeliveredImportFixture {
  let library: RecipeLibrary
  let store: FileRecipeEditingStore
  let kitchenID: Kitchen.ID
  let organization: SwiftDataRecipeOrganizationRepository

  func folders() throws -> FolderLibrary { try organization.load(in: kitchenID).folders }

  func updateOrganization(_ change: FolderIntent) throws {
    try organization.accept(organization.load(in: kitchenID).prepare(folder: change), firstSave: nil)
  }
}

@MainActor
private struct DeliveredImportSamples: SampleRecipeProviding {
  func recipes(in kitchenID: Kitchen.ID) throws -> [StoredRecipe] { [] }
}

@MainActor
private final class InterruptibleAuthoringStore: DeliveredRecipeImportStoring {
  enum Interruption { case anyWrite, cleanup }
  let base: FileRecipeEditingStore
  var interruption: Interruption?

  init(base: FileRecipeEditingStore) { self.base = base }

  func load() throws -> [RecipeEditingRecord] { try base.load() }
  func save(_ drafts: [RecipeEditingRecord]) throws { try base.save(drafts) }

  func loadAuthoring() throws -> (drafts: [RecipeEditingRecord], deliveries: [RecipeImportDelivery]) {
    try base.loadAuthoring()
  }

  func saveAuthoring(_ drafts: [RecipeEditingRecord], deliveries: [RecipeImportDelivery]) throws {
    if interruption == .anyWrite || (interruption == .cleanup && drafts.isEmpty) {
      throw CocoaError(.fileWriteNoPermission)
    }
    try base.saveAuthoring(drafts, deliveries: deliveries)
  }
}
