// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

@MainActor
struct CoreSpotlightRecipeIndex: RecipeSpotlightIndexing {
  private static let domain = "saved-recipes"
  private let index: CSSearchableIndex

  private init() {
#if os(iOS)
    index = CSSearchableIndex(name: "KitchenMemory.saved-recipes", protectionClass: .complete)
#else
    index = CSSearchableIndex(name: "KitchenMemory.saved-recipes")
#endif
  }

  static func makeIfAvailable() -> Self? {
    guard CSSearchableIndex.isIndexingAvailable() else { return nil }
    return Self()
  }

  func clear() async throws { try await index.deleteSearchableItems(withDomainIdentifiers: [Self.domain]) }
  func remove(_ ids: [String]) async throws { try await index.deleteSearchableItems(withIdentifiers: ids) }

  func upsert(_ entries: [RecipeSpotlightEntry]) async throws {
    try await index.indexSearchableItems(entries.map { entry in
      let attributes = CSSearchableItemAttributeSet(contentType: .text)
      attributes.title = entry.title
      attributes.contentDescription = entry.summary
      attributes.textContent = entry.text
      let item = CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: Self.domain, attributeSet: attributes)
      item.expirationDate = .distantFuture
      return item
    })
  }
}
