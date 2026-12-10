// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// One scoped read covers all scenes, including those that have yet to reopen.
/// A failed read never grants permission, even for otherwise independent activity.
enum SessionHistoryEvidence: Equatable {
  case available([UUID: CookingSession.ID])
  case unavailable

  var isClear: Bool { self == .available([:]) }

  func blocks(_ id: CookingSession.ID, excluding sceneID: UUID? = nil) -> Bool {
    guard case let .available(pending) = self else { return true }
    return pending.contains { $0.key != sceneID && $0.value == id }
  }
}

@MainActor
extension CookingSessionDelivery {
  func checkHistory() -> SessionHistoryEvidence {
    do { return .available(try readPendingHistory()) } catch { return .unavailable }
  }

  var historyBusy: Bool { historyInFlight || otherHistoryDeliveryInFlight() }

  /// A new history operation, Finish or photo approval must be first in line.
  func canBeginExclusiveWork() -> Bool {
    !historyBusy && pendingCommands.isEmpty && pendingHistoryPublication == nil
      && !hasApprovedPhotoWork && checkHistory().isClear
  }

  /// The originating scene can finish its own frozen operation. Other scenes
  /// cannot overtake it, even after a suspension in the history host.
  func admitsHistory(for id: CookingSession.ID, in sceneID: UUID) -> Bool {
    !pendingCommands.contains { $0.sessionID == id } && !photoDeliveryFailed
      && !photoBatches.contains { $0.sessionID == id && $0.phase == .approved }
      && !checkHistory().blocks(id, excluding: sceneID)
  }
}
