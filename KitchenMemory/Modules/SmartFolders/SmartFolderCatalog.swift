// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation

@MainActor
@Observable
final class SmartFolderCatalog {
  let service: SmartFolders
  private(set) var folders: [SmartFolder] = []
  private(set) var unavailable = false

  init(service: SmartFolders) { self.service = service; refresh() }

  func refresh() {
    do {
      folders = try service.load()
      unavailable = false
    } catch {
      unavailable = true
    }
  }
}

/// This state belongs to a library window, not the prepared application graph.
@MainActor
@Observable
final class SmartFolderWindow {
  private(set) var id: SmartFolder.ID?
  private(set) var working: SmartFolderQuery?
  private(set) var observed: SmartFolder?

  func select(_ folder: SmartFolder) {
    id = folder.id
    working = nil
    observed = nil
  }

  func leave() {
    id = nil
    working = nil
    observed = nil
  }

  func explore(_ folder: SmartFolder, query: SmartFolderQuery) {
    guard folder.id == id else { return }
    if observed == nil { observed = folder }
    working = query
  }

  func resetExploration() {
    working = nil
    observed = nil
  }

  func selected(in catalog: SmartFolderCatalog) -> SmartFolder? {
    guard !catalog.unavailable else { return nil }
    return catalog.folders.first { $0.id == id }
  }
}

extension SmartFolder {
  var firstDefinition: SmartFolderDefinition? {
    variants.compactMap { choice in
      if case .definition(let definition) = choice { return definition }
      return nil
    }.first
  }
}
