// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

nonisolated enum RecipeIntegrationReference: Equatable, Sendable {
  case recipe(Recipe.ID)
  case imported(UUID)

  init?(identifier: String) {
    let pieces = identifier.split(separator: ":", omittingEmptySubsequences: false)
    guard pieces.count == 2, let id = UUID(uuidString: String(pieces[1])) else { return nil }
    switch pieces[0] {
    case "recipe": self = .recipe(.init(rawValue: id))
    case "import": self = .imported(id)
    default: return nil
    }
  }

  var identifier: String {
    switch self {
    case .recipe(let id): "recipe:" + id.rawValue.uuidString
    case .imported(let id): "import:" + id.uuidString
    }
  }
}

struct RecipeFindCriteria: Equatable, Sendable {
  var text: String = ""
  var location: RecipeOrganizationFilter.Location = .all
  var tags: Set<Tag.ID> = []
  var untagged = false
}

struct RecipeURLImportRequest: Equatable, Sendable {
  let id: UUID
  let url: URL
  var automaticSave = false
  var organization: PendingRecipeOrganization = .init()
  var isSafariDelivery = false
}

struct SafariRecipeImportResult: Equatable, Sendable {
  let result: RecipeURLImportResult
  let placement: RecipeImportPlacement?

  var destinationNotice: LocalizedStringResource? {
    placement == .destinationUnavailable ? .integrationSafariSavedUnfiled : nil
  }
}

enum RecipeURLImportResult: Equatable, Sendable {
  case review(RecipeIntegrationReference)
  case saved(RecipeIntegrationReference)
  case publicationNeedsAttention(RecipeIntegrationReference)
}

enum RecipeIntegrationFailure: Error, Equatable, Sendable {
  case libraryUnavailable
  case needsSetup
  case invalidReference
  case invalidFilter
  case itemUnavailable
  case draftVeto
  case windowUnavailable
  case conflictingImport
  case importUnavailable
  case noCandidate
  case disallowedAddress
  case pageTooLarge
  case unsupportedPage
  case network
}
