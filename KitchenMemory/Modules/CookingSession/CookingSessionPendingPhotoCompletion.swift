// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit

@MainActor
extension CookingSessionPresentationModel {
  /// Completes reviewed attachment work before the caller returns to its Finish decisions.
  func completePendingPhotoWork(sessionID: CookingSession.ID, history: OrganizationHistoryPresentation?,
                                completion: @escaping (Bool) -> Void) {
    guard let session = currentSession, session.id == sessionID, session.lifecycle != .finished else {
      completion(false)
      return
    }
    if session.lifecycle == .stopped {
      guard resumeCurrentSession(), currentSession?.lifecycle == .active else {
        completion(false)
        return
      }
    }
    let batches = delivery.photoBatches.filter { $0.sessionID == sessionID }
    if let history, let batch = batches.first, batch.phase == .review {
      let submitted = submitPhotoHistory(.attach(batch), sessionID: sessionID,
        history: history) { [weak self] accepted in
        guard let self, accepted, self.currentSessionID == sessionID else { completion(false); return }
        Task { @MainActor in
          self.completePendingPhotoWork(sessionID: sessionID, history: history, completion: completion)
        }
      }
      if !submitted { completion(false) }
      return
    }
    do {
      for batch in batches {
        if batch.phase == .approved {
          retryPendingCommands()
        } else if batch.phase == .review {
          _ = try delivery.approvePhotoWork(batch.id)
        }
      }
      completion(currentSessionID == sessionID && !delivery.photoBatches.contains { $0.sessionID == sessionID })
    } catch { completion(false) }
  }
}
