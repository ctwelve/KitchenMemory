// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

/// Applies the local timer choice after the application has revalidated Finish.
@MainActor
enum CookingTimerFinishChoice {
  case keepRunning
  case cancelRunning

  func finish(sessionID: UUID, timers: CookingTimers?, now: Date = .now, perform: () -> Void) {
    guard self == .keepRunning || timers?.cancelRunning(sessionID: sessionID, now: now) != false else { return }
    perform()
  }
}
