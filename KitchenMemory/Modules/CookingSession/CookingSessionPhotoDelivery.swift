// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

@MainActor
extension CookingSessionDelivery {
  /// Clears file-owned work before shared deletion, surfacing cleanup failure to the reset owner.
  func prepareForKitchenReset() throws {
    do { try photoStore?.reset() } catch {
      photoDeliveryFailed = true
      throw error
    }
    photoImportTokens.removeAll()
    photoBatches = []
    photoDeliveryFailed = false
  }


  var hasApprovedPhotoWork: Bool { photoBatches.contains { $0.phase == .approved } || photoDeliveryFailed }

  func beginPhotoImport(_ sessionID: CookingSession.ID) -> UUID? {
    guard photoImportTokens[sessionID] == nil, !photoBatches.contains(where: { $0.sessionID == sessionID }) else {
      return nil
    }
    let token = UUID()
    photoImportTokens[sessionID] = token
    return token
  }

  func completePhotoImport(_ token: UUID, sessionID: CookingSession.ID) -> Bool {
    guard photoImportTokens[sessionID] == token else { return false }
    photoImportTokens[sessionID] = nil
    return true
  }

  func reloadPhotoStaging() {
    do { photoBatches = try photoStore?.load() ?? []; photoDeliveryFailed = false } catch {
      photoDeliveryFailed = true
    }
  }

  func stagePhotos(_ inputs: [SessionPhotoInput], sessionID: CookingSession.ID, failed: Int, at time: Date) throws {
    guard let photoStore else { throw CocoaError(.fileWriteUnknown) }
    _ = try photoStore.stage(inputs, sessionID: sessionID, failedSelections: failed, at: time)
    reloadPhotoStaging()
  }

  func approvePhotoWork(_ id: UUID) throws -> Bool {
    guard let photoStore, !historyRecoveryUnavailable(), !historyInFlight, !otherHistoryDeliveryInFlight(),
          pendingCommands.isEmpty, pendingHistorySessions().isEmpty, !hasApprovedPhotoWork else { return false }
    try photoStore.approve(id)
    reloadPhotoStaging()
    _ = retry()
    return !photoBatches.contains { $0.id == id }
  }

  /// The same owner drains earlier commands before taking an approved photo batch from disk.
  /// It never replaces a retained batch's immutable intention when retrying.
  func retryApprovedPhotoWork() {
    reloadPhotoStaging()
    guard let photoStore, !photoDeliveryFailed, pendingHistorySessions().isEmpty else { return }
    for batch in photoBatches where batch.phase == .approved {
      do {
        let result = try service.attachPhotos(photoStore.inputs(for: batch), intention: batch.intention)
        switch result {
        case .accepted: try photoStore.remove(batch.id)
        case .attention(.commandNotAllowed(lifecycle: .finished)): try photoStore.detach(batch.id)
        case .attention: return
        }
      } catch {
        photoDeliveryFailed = true
        return
      }
      reloadPhotoStaging()
      photoDeliveryDidChange()
    }
  }
}

@MainActor
extension CookingSessionPresentationModel {
  func submitPhotoHistory(_ operation: SessionPhotoHistoryOperation, sessionID: CookingSession.ID,
                          history: OrganizationHistoryPresentation, completion: @escaping (Bool) -> Void = { _ in })
    -> Bool {
    delivery.submitHistory({
      await history.submitHistoryChange { try await history.history.photos(sessionID, operation: operation) }
    }, completion: { [weak self] accepted in
      self?.reload(preservingNavigation: true)
      completion(accepted)
    })
  }
}
