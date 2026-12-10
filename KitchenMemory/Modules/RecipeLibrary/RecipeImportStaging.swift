// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

extension RecipeLibraryModel {
  func stageImports(_ options: [RecipeImportOption]) throws {
    guard authoringOwnerEpoch() != nil else { throw RecipeIntegrationFailure.libraryUnavailable }
    try drafts.stage(options)
  }

  @discardableResult
  func beginImportReview(_ option: RecipeImportOption) -> Bool {
    guard authoringOwnerEpoch() != nil else { return false }
    guard let candidate = drafts.review(option) else { return false }
    return navigation.move(to: .editor(candidate.id))
  }

  @discardableResult
  func acceptImportCandidate(_ id: UUID) -> Bool {
    guard authoringOwnerEpoch() != nil else { return false }
    guard let candidate = drafts.drafts.first(where: { $0.id == id }) else { return false }
    guard navigation.move(to: .editor(candidate.id)) else { return false }
    return drafts.accept(id)
  }
}
