// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class NativeImportOwnerTests: XCTestCase {
  func testPreparedNativeImportAndTimerAnnouncementsFollowTheLiveOwner() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    app.libraryModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let drafts = app.libraryModel.drafts.drafts.map(\.id)
    XCTAssertFalse(drafts.isEmpty)
    let kitchen = try XCTUnwrap(app.recipeRepository.kitchens().first)
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let timer = try XCTUnwrap(app.cookingTimers.start(name: "Private Recipe", duration: 30,
      sessionID: UUID(), instructionID: nil, now: origin))
    try app.recipeRepository.save(Kitchen(id: kitchen.id, ownerID: .init(rawValue: "other-owner"), name: kitchen.name))
    XCTAssertFalse(app.storeRefresh.perform())
    XCTAssertFalse(app.libraryModel.resetKitchen())
    XCTAssertEqual(app.libraryModel.drafts.drafts.map(\.id), drafts)

    do {
      _ = try await app.libraryModel.importRecipe(from: URL(fileURLWithPath: "/unavailable-recipe"))
      XCTFail("The live owner check must run before native import fetch.")
    } catch {
      XCTAssertEqual(error as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertTrue(app.cookingTimers.takeNewlyElapsed(now: origin.addingTimeInterval(60)).isEmpty)
    try app.recipeRepository.save(kitchen)
    await app.storeRefresh.revalidateOwner()
    XCTAssertEqual(app.cookingTimers.takeNewlyElapsed(now: origin.addingTimeInterval(61)).map(\.id), [timer])
  }

  func testOwnerRejectionDuringNativeFetchKeepsItsResponseOutOfDrafts() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let importer = PausedNativeImporter()
    let kitchen = try XCTUnwrap(app.recipeRepository.kitchens().first)
    let library = RecipeLibrary(kitchenID: kitchen.id, repository: app.recipeRepository,
      samples: BundledSampleRecipeProvider(), importer: importer,
      sampleFolderName: "Samples", sampleTagName: "sample")
    let model = RecipeLibraryModel(library: library,
      samplePreferences: VolatileKitchenPreferencesStore(), kitchenWasCreated: false)
    var epoch: UInt64? = 0
    model.authoringOwnerEpoch = { epoch }
    let url = try XCTUnwrap(URL(string: "https://example.com/soup"))
    let request = Task { try await model.importRecipe(from: url) }
    await importer.waitUntilStarted()
    epoch = nil
    await importer.finish()
    do {
      _ = try await request.value
      XCTFail("A response must not author drafts after its owner was rejected.")
    } catch {
      XCTAssertEqual(error as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertTrue(model.drafts.drafts.isEmpty)
    XCTAssertNil(model.editor)
    XCTAssertTrue(try library.load().recipes.isEmpty)
  }
}

private actor PausedNativeImporter: RecipeImportServing {
  private var started = false
  private var startWaiter: CheckedContinuation<Void, Never>?
  private var response: CheckedContinuation<[RecipeImportOption], Never>?

  func importRecipe(from url: URL) async throws -> [RecipeImportOption] {
    started = true
    return await withCheckedContinuation { continuation in
      response = continuation
      startWaiter?.resume()
      startWaiter = nil
    }
  }

  func waitUntilStarted() async {
    guard !started else { return }
    await withCheckedContinuation { startWaiter = $0 }
  }

  func finish() {
    response?.resume(returning: [RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
      draft: RecipeDraft(title: "Private Soup"), concerns: [])])
    response = nil
  }
}
