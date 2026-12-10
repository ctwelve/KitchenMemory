// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

@MainActor protocol CookingTimerAlerting {
  func access() async -> CookingTimerAlertAccess
  func requestAccess() async throws
  func reconcile(_ desired: [CookingTimerAlertRequest], now: Date) async throws
  func remove(_ ids: Set<UUID>)
}

@MainActor protocol CookingTimerStoring {
  func load() throws -> [CookingTimer]
  func save(_ timers: [CookingTimer]) throws
}

