// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation

/// One writer for the app's Recipe search projection across library preparations.
/// Retirement discards queued snapshots and clears the domain after any in-flight
/// operation completes. A subsequent projection requires both ownership and a
/// successful clear.
@MainActor
final class RecipeSpotlight {
  private let index: any RecipeSpotlightIndexing
  private weak var model: RecipeLibraryModel?
  private var ownerIsValidated = false
  private var ownerGeneration = 0
  private var indexed: [String: RecipeSpotlightEntry]?
  private var pending: [StoredRecipe]?
  private var clearRequested = false
  private var task: Task<Void, Never>?

  init(index: any RecipeSpotlightIndexing) { self.index = index }

  /// Starts preparation without carrying over a previous graph's authority.
  func beginPreparation() {
    model = nil
    invalidatePendingUpdates()
    requestClear()
  }

  func follow(_ model: RecipeLibraryModel, ownerIsValidated: Bool) {
    self.model = model
    observe(model)
    if ownerIsValidated { resume(model) }
  }

  func resume(_ model: RecipeLibraryModel) {
    guard self.model === model else { return }
    ownerIsValidated = true
    refresh(model)
  }

  func suspend(_ model: RecipeLibraryModel) {
    guard self.model === model else { return }
    invalidatePendingUpdates()
  }

  func retire(_ model: RecipeLibraryModel) {
    guard self.model === model else { return }
    invalidatePendingUpdates()
    requestClear()
  }

  func finishPendingUpdates() async { await task?.value }

  private func observe(_ model: RecipeLibraryModel) {
    withObservationTracking {
      _ = model.recipes
      _ = model.drafts.deliveryEpoch
    } onChange: { [weak self, weak model] in
      Task { @MainActor in
        guard let self, let model, self.model === model else { return }
        self.observe(model)
        self.refresh(model)
      }
    }
  }

  private func refresh(_ model: RecipeLibraryModel) {
    guard ownerIsValidated, let contents = try? model.library.load() else { return }
    pending = contents.recipes
    schedule()
  }

  private func invalidatePendingUpdates() {
    ownerIsValidated = false
    ownerGeneration &+= 1
    pending = nil
  }

  private func requestClear() {
    guard task != nil || indexed?.isEmpty != true else { return }
    clearRequested = true
    schedule()
  }

  private func schedule() {
    guard task == nil else { return }
    task = Task { [weak self] in
      await self?.drainUpdates()
    }
  }

  private func drainUpdates() async {
    while clearRequested || pending != nil {
      let generation = ownerGeneration
      let snapshot = pending
      pending = nil
      if clearRequested {
        indexed = nil
        clearRequested = false
      }
      do {
        if indexed == nil {
          try await index.clear()
          indexed = [:]
        }
        if let snapshot, generation == ownerGeneration {
          try await reconcile(snapshot, generation: generation)
        }
      } catch {
        // Retry the clear at the next opportunity before writing any snapshot.
        indexed = nil
      }
    }
    task = nil
  }

  private func reconcile(_ snapshot: [StoredRecipe], generation: Int) async throws {
    let previous = indexed ?? [:]
    let desired = Dictionary(uniqueKeysWithValues: snapshot.map {
      let entry = RecipeSpotlightEntry($0)
      return (entry.id, entry)
    })
    let removed = previous.keys.filter { desired[$0] == nil }
    let changed = desired.values.filter { previous[$0.id] != $0 }
    if !removed.isEmpty {
      try await index.remove(removed)
      guard generation == ownerGeneration else {
        indexed = nil
        return
      }
    }
    if !changed.isEmpty { try await index.upsert(changed) }
    indexed = generation == ownerGeneration ? desired : nil
  }
}

private extension RecipeSpotlightEntry {
  init(_ recipe: StoredRecipe) {
    let revision = recipe.revision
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
    self.init(id: RecipeIntegrationReference.recipe(recipe.id).identifier, title: revision.title,
      summary: revision.summary, text: chunks.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
  }
}
