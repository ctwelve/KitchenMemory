// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

/// Atomic, non-syncing application support beside the local presentation stores.
@MainActor
struct CookingTimerFileStore: CookingTimerStoring {
  let file: URL

  func load() throws -> [CookingTimer] {
    let data: Data
    do {
      data = try Data(contentsOf: file)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return []
    }
    let timers = try JSONDecoder().decode([CookingTimer].self, from: data)
    guard timers.allSatisfy(\.isValid), Set(timers.map(\.id)).count == timers.count else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return timers
  }

  func save(_ timers: [CookingTimer]) throws {
    var directory = file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var resourceValues = URLResourceValues()
    resourceValues.isExcludedFromBackup = true
    try directory.setResourceValues(resourceValues)
    try JSONEncoder().encode(timers).write(to: file, options: .atomic)
  }
}

/// Tests and previews never call the native notification center.
@MainActor final class VolatileCookingTimerStore: CookingTimerStoring {
  private var timers: [CookingTimer] = []
  func load() throws -> [CookingTimer] { timers }
  func save(_ timers: [CookingTimer]) throws { self.timers = timers }
}

@MainActor struct InertCookingTimerAlerts: CookingTimerAlerting {
  func access() async -> CookingTimerAlertAccess { .denied }
  func requestAccess() async throws {}
  func reconcile(_ desired: [CookingTimerAlertRequest], now: Date) async throws {}
  func remove(_ ids: Set<UUID>) {}
}
