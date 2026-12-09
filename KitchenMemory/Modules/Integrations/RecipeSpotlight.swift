// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreSpotlight
import Foundation
import KitchenKit
import Observation
import UniformTypeIdentifiers

/// Only current, ordinarily visible recipes are eligible. This is a projection,
/// not storage authority, and never contains raw source captures or draft content.
struct RecipeSpotlightEntry: Equatable, Sendable {
  let id: String
  let title: String
  let summary: String?
  let text: String

  init(_ recipe: StoredRecipe) {
    let revision = recipe.revision
    id = RecipeIntegrationReference.recipe(recipe.id).identifier
    title = revision.title
    summary = revision.summary
    var chunks = [
      revision.summary, revision.authorName, revision.source?.title,
      revision.source?.authorName, revision.source?.publisherName, revision.source?.canonicalURL?.host(),
    ]
    for section in revision.ingredientSections {
      chunks.append(section.title)
      for item in section.ingredients {
        chunks += [
          item.originalText, item.customDisplayText, item.ingredientText, item.unitText,
          item.preparation, item.note,
        ]
      }
    }
    for section in revision.instructionSections {
      chunks.append(section.title)
      for step in section.steps { chunks += [step.name, step.text] }
    }
    text = chunks.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
  }
}

@MainActor
protocol RecipeSpotlightIndexing {
  func clear() async throws
  func remove(_ ids: [String]) async throws
  func upsert(_ entries: [RecipeSpotlightEntry]) async throws
}

@MainActor
struct CoreSpotlightRecipeIndex: RecipeSpotlightIndexing {
  private static let domain = "saved-recipes"
  private let index: CSSearchableIndex

  init() {
#if os(iOS)
    index = CSSearchableIndex(name: "KitchenMemory.saved-recipes", protectionClass: .complete)
#else
    index = CSSearchableIndex(name: "KitchenMemory.saved-recipes")
#endif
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

/// Serial reconciliation for successful local snapshots. If the system rejects
/// an update, the next opportunity rebuilds only our owned domain.
@MainActor
final class RecipeSpotlight {
  private let index: any RecipeSpotlightIndexing
  private var indexed: [String: RecipeSpotlightEntry]?
  private var pending: [StoredRecipe]?
  private var task: Task<Void, Never>?

  init(index: any RecipeSpotlightIndexing) { self.index = index }

  static func attach(to model: RecipeLibraryModel, inMemory: Bool) -> RecipeSpotlight? {
    guard !inMemory, CSSearchableIndex.isIndexingAvailable() else { return nil }
    let spotlight = RecipeSpotlight(index: CoreSpotlightRecipeIndex())
    spotlight.follow(model)
    return spotlight
  }

  func refresh(_ model: RecipeLibraryModel) {
    if let contents = try? model.library.load() { submit(contents.recipes) }
  }

  func follow(_ model: RecipeLibraryModel) {
    withObservationTracking {
      _ = model.recipes
      _ = model.drafts.deliveryEpoch
    } onChange: { [weak self, weak model] in
      Task { @MainActor in
        guard let self, let model else { return }
        self.follow(model)
      }
    }
    refresh(model)
  }

  func submit(_ recipes: [StoredRecipe]) {
    pending = recipes
    guard task == nil else { return }
    task = Task { [weak self] in
      guard let self else { return }
      while let snapshot = pending {
        pending = nil
        do { try await reconcile(snapshot) } catch { indexed = nil }
      }
      task = nil
    }
  }

  func finishPendingUpdates() async { await task?.value }

  private func reconcile(_ snapshot: [StoredRecipe]) async throws {
    let previous = indexed ?? [:]
    let desired = Dictionary(uniqueKeysWithValues: snapshot.map {
      let entry = RecipeSpotlightEntry($0)
      return (entry.id, entry)
    })
    if indexed == nil { try await index.clear() }
    let removed = previous.keys.filter { desired[$0] == nil }
    let changed = desired.values.filter { previous[$0.id] != $0 }
    if !removed.isEmpty { try await index.remove(removed) }
    if !changed.isEmpty { try await index.upsert(changed) }
    indexed = desired
  }
}
