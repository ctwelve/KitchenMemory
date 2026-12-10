// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// Atomic local delivery storage. The app supplies its scoped file location.
@MainActor
struct FilePlannedCookStartStore: PlannedCookStartStoring {
  let url: URL

  func load() throws -> [PlannedCook.ID: PlannedCookStartIntention] {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
      return [:]
    }
    return try JSONDecoder().decode([PlannedCook.ID: PlannedCookStartIntention].self, from: data)
  }

  func save(_ pending: [PlannedCook.ID: PlannedCookStartIntention]) throws {
    var directory = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var resources = URLResourceValues()
    resources.isExcludedFromBackup = true
    try directory.setResourceValues(resources)
    try JSONEncoder().encode(pending).write(to: url, options: .atomic)
  }

  func clear() throws {
    do {
      try FileManager.default.removeItem(at: url)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {}
  }
}

@MainActor
final class VolatilePlannedCookStartStore: PlannedCookStartStoring {
  private var pending: [PlannedCook.ID: PlannedCookStartIntention] = [:]

  func load() throws -> [PlannedCook.ID: PlannedCookStartIntention] { pending }
  func save(_ pending: [PlannedCook.ID: PlannedCookStartIntention]) throws { self.pending = pending }
  func clear() throws { pending = [:] }
}
