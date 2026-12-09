// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

extension SwiftDataRecipeRepository: RecipeComponentDependencyReading {
  /// Admission uses current accepted authority. Retained historical pins do not block ordinary deletion.
  func requireNoCurrentComponentDependents(of recipeID: Recipe.ID, in kitchenID: Kitchen.ID) throws {
    let dependents = try currentComponentDependents(of: recipeID, in: kitchenID)
    if !dependents.isEmpty { throw RecipeComponentError.maintainedDependents(dependents) }
  }

  public func currentComponentDependents(of recipeID: Recipe.ID, in kitchenID: Kitchen.ID) throws -> [Recipe.ID] {
    let parents = try allComponentOwners(of: recipeID, in: kitchenID)
    var dependents: [Recipe.ID] = []
    for parent in parents {
      switch try recipeAuthority(id: parent) {
      case .available(let value):
        if value.current.components.contains(where: { $0.recipeID == recipeID }) { dependents.append(parent) }
      case .deleted, .pruned:
        continue
      case .recovery(.competingSelections):
        let comparisons = try reconciliations(in: kitchenID)
        guard let disputed = comparisons.first(where: { $0.recipeID == parent }) else {
          throw RecipeComponentError.dependencyEvidenceUnavailable
        }
        if disputed.revisions.contains(where: { $0.components.contains { $0.recipeID == recipeID } }) {
          dependents.append(parent)
        }
      default:
        throw RecipeComponentError.dependencyEvidenceUnavailable
      }
    }
    return dependents.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
  }

  /// Physical pruning must preserve the pinned payload and private media reachable from surviving Revisions.
  func hasHistoricalComponentDependents(of recipeID: Recipe.ID, in kitchenID: Kitchen.ID) throws -> Bool {
    try !allComponentOwners(of: recipeID, in: kitchenID).isEmpty
  }

  private func allComponentOwners(of recipeID: Recipe.ID, in kitchenID: Kitchen.ID) throws -> Set<Recipe.ID> {
    let kitchen = kitchenID.rawValue
    let records = try context.fetch(FetchDescriptor<RecipeRevisionRecord>(
      predicate: #Predicate { $0.componentsData != nil }
    ))
    guard !records.isEmpty else { return [] }
    let roots = try context.fetch(FetchDescriptor<RecipeRecord>(predicate: #Predicate { $0.kitchenID == kitchen }))
    let saves = try context.fetch(FetchDescriptor<RecipeSaveRecord>(predicate: #Predicate { $0.kitchenID == kitchen }))
    let candidates = Set(roots.map(\.id)).union(saves.map(\.recipeID))
    var owners: Set<Recipe.ID> = []
    let decoder = JSONDecoder()
    for row in records where row.recipeID != recipeID.rawValue && candidates.contains(row.recipeID) {
      guard let data = row.componentsData, let links = try? decoder.decode([RecipeComponentLink].self, from: data)
      else { throw RecipeComponentError.dependencyEvidenceUnavailable }
      if links.contains(where: { $0.recipeID == recipeID }) { owners.insert(.init(rawValue: row.recipeID)) }
    }
    return owners
  }
}
