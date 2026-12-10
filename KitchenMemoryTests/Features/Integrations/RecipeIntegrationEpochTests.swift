// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class RecipeIntegrationEpochTests: XCTestCase {
  func testImportCannotAdoptAnOwnerValidationThatArrivesAfterItsRequest() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    var validations = 0
    var fetched = false
    let actions = RecipeIntegrationActions(model: app.libraryModel, ownerEpoch: {
      validations += 1
      // The original admission is retired before the queued import begins.
      // A later successful owner check cannot authorize that older request.
      return validations == 1 ? 0 : 2
    }, fetch: { _ in
      fetched = true
      return [RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
        draft: RecipeDraft(title: "Private Soup"), concerns: [])]
    })
    let request = RecipeURLImportRequest(id: UUID(),
      url: try XCTUnwrap(URL(string: "https://example.com/soup")), automaticSave: true)
    do {
      _ = try await actions.importURL(request)
      XCTFail("A request whose original owner admission expired must be rejected.")
    } catch {
      XCTAssertEqual(error as? RecipeIntegrationFailure, .libraryUnavailable)
    }
    XCTAssertFalse(fetched)
    XCTAssertNil(app.libraryModel.drafts.importDeliveryReference(request.id))
    XCTAssertTrue(try app.libraryModel.library.load().recipes.isEmpty)
  }
}
