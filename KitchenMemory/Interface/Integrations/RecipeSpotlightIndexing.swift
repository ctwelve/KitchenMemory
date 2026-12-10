// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

/// Searchable fields projected from a current, ordinarily visible saved Recipe.
struct RecipeSpotlightEntry: Equatable, Sendable {
  let id: String
  let title: String
  let summary: String?
  let text: String
}

/// The device-local, app-owned Recipe search domain.
@MainActor
protocol RecipeSpotlightIndexing {
  /// Clears only the app's Recipe projection.
  func clear() async throws
  func remove(_ ids: [String]) async throws
  func upsert(_ entries: [RecipeSpotlightEntry]) async throws
}
