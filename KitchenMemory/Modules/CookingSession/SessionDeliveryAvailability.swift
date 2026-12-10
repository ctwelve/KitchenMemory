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
  /// Refresh the display at the same boundary where commands obtain current evidence.
  @discardableResult
  func checkHistory() -> SessionHistoryEvidence {
    let evidence: SessionHistoryEvidence
    do { evidence = .available(try readPendingHistory()) } catch { evidence = .unavailable }
    if displayedHistory != evidence { displayedHistory = evidence }
    return evidence
  }

  /// SwiftUI reads only observable state. Commands always use checkHistory().
  var hasPendingWork: Bool { localWorkPending || !displayedHistory.isClear }

  private var localWorkPending: Bool {
    historyBusy || !pendingCommands.isEmpty || pendingHistoryPublication != nil || hasApprovedPhotoWork
  }

  var historyBusy: Bool { historyInFlight || otherHistoryDeliveryInFlight() }

  /// A new history operation, Finish or photo approval must be first in line.
  func canBeginExclusiveWork() -> Bool {
    !localWorkPending && checkHistory().isClear
  }

  /// The originating scene can finish its own frozen operation. Other scenes
  /// cannot overtake it, even after a suspension in the history host.
  func admitsHistory(for id: CookingSession.ID, in sceneID: UUID) -> Bool {
    !pendingCommands.contains { $0.sessionID == id } && !photoDeliveryFailed
      && !photoBatches.contains { $0.sessionID == id && $0.phase == .approved }
      && !checkHistory().blocks(id, excluding: sceneID)
  }
}
