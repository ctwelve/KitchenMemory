// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

struct CookingSessionPhotoSelection {
  let inputs: [SessionPhotoInput]
  let failed: Int
}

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

  /// Caption consent may lead to retrying this Session's photos before Finish.
  func canDiscardCaptionsBeforeFinish(in sessionID: CookingSession.ID) -> Bool {
    reloadPhotoStaging()
    guard !historyBusy, pendingCommands.isEmpty, pendingHistoryPublication == nil,
          !photoDeliveryFailed, checkHistory().isClear else { return false }
    return !photoBatches.contains { $0.phase == .approved && $0.sessionID != sessionID }
  }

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

  /// Each chooser captures its opening token. A valid result can still be staged after remote Finish.
  @discardableResult
  func receivePhotoImport(_ token: UUID, sessionID: CookingSession.ID, at time: Date,
                          prepare: () throws -> CookingSessionPhotoSelection?) throws -> Bool {
    guard completePhotoImport(token, sessionID: sessionID), let selection = try prepare() else { return false }
    try stagePhotos(selection.inputs, sessionID: sessionID, failed: selection.failed, at: time)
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

  func preparePhotoContinuation(_ id: UUID, from sourceID: CookingSession.ID, at time: Date)
    throws -> PendingCookingSessionCommand {
    guard let photoStore else { throw CocoaError(.fileWriteUnknown) }
    let transfer = try photoStore.reserveTransfer(id, from: sourceID, at: time)
    reloadPhotoStaging()
    return .continueSessionWithPhotos(sourceSessionID: sourceID, transfer: transfer)
  }

  func completePhotoTransfer(_ transfer: StagedSessionPhotoTransfer, into session: CookingSessionProjection) throws {
    guard let photoStore else { throw CocoaError(.fileWriteUnknown) }
    try photoStore.completeTransfer(transfer, into: session)
    reloadPhotoStaging()
  }

  func stagedPhotoBytes(_ photo: SessionPhoto) throws -> Data? {
    try photoStore?.bytes(for: photo)
  }

  func exportPhotoWork(_ batch: StagedSessionPhotoBatch) throws -> [SessionPhotoInput]? {
    try photoStore?.inputs(for: batch)
  }

  func editPhotoWork(_ id: UUID, photoID: SessionPhoto.ID, caption: String?, target: SessionProgressTarget?) throws {
    guard let photoStore else { throw CocoaError(.fileWriteUnknown) }
    try photoStore.edit(id, photoID: photoID, caption: caption, target: target)
    reloadPhotoStaging()
  }

  func discardPhotoWork(_ ids: [UUID]) throws {
    guard let photoStore else { throw CocoaError(.fileWriteUnknown) }
    guard canBeginExclusiveWork() else { throw CookingSessionLogicError.invalidIntention }
    for id in ids { try photoStore.remove(id) }
    reloadPhotoStaging()
  }

  func approvePhotoWork(_ id: UUID) throws -> Bool {
    guard let photoStore, canBeginExclusiveWork() else { return false }
    try photoStore.approve(id)
    reloadPhotoStaging()
    _ = retry()
    return !photoBatches.contains { $0.id == id }
  }

  /// The same owner drains earlier commands before taking an approved photo batch from disk.
  /// It never replaces a retained batch's immutable intention when retrying.
  func retryApprovedPhotoWork() {
    reloadPhotoStaging()
    guard let photoStore, !photoDeliveryFailed else { return }
    for batch in photoBatches where batch.phase == .approved {
      guard !historyBusy, pendingCommands.isEmpty, pendingHistoryPublication == nil,
            checkHistory().isClear else { return }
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
  func resolvePhotoConflict(_ resolution: SessionPhotoConflictResolution, in sessionID: CookingSession.ID) -> Bool {
    guard let session = currentSession, session.id == sessionID,
          session.lifecycle == .active, session.disposition == .ordinary else { return false }
    return submitCommand { .resolvePhotoConflict(factID: .init(), sessionID: sessionID,
      authoredAt: now(), resolution: resolution) }
  }

  func continueWithPendingPhotos(_ id: UUID, from sourceID: CookingSession.ID) -> Bool {
    guard delivery.canBeginExclusiveWork(),
          finishedSessions.contains(where: { $0.id == sourceID }) else { return false }
    return submitCommand { try delivery.preparePhotoContinuation(id, from: sourceID, at: now()) }
  }

  func submitPhotoHistory(_ operation: SessionPhotoHistoryOperation, sessionID: CookingSession.ID,
                          history: OrganizationHistoryPresentation, completion: @escaping (Bool) -> Void = { _ in })
    -> Bool {
    var outcome: RecipeOrganizationHistory.SessionEditOutcome?
    let preparedEdit: RecipeOrganizationHistory.PreparedSessionEdit? = if case .changeCaption = operation {
      { outcome = $0 }
    } else { nil }
    return delivery.submitHistory({ [weak self] in
      var unchangedCaption = false
      let accepted = await history.submitHistoryChange {
        do {
          let result = try await history.history.photos(sessionID, operation: operation, preparedEdit: preparedEdit)
          if case .rejected = result, case let .changeCaption(_, observed, replacement) = operation {
            unchangedCaption = observed.map { Data($0.utf8) } == replacement.map { Data($0.utf8) }
          }
          return result
        } catch RecipeOrganizationHistoryError.photoMetadataConsentChanged {
          self?.present(.photoMetadataConsentChanged)
          return .rejected
        }
      }
      return accepted || unchangedCaption
    }, completion: { [weak self] accepted in
      if accepted, self?.issue == .photoMetadataConsentChanged { self?.dismissIssuePresentation() }
      self?.reload(preservingNavigation: true)
      if case .changeCaption = operation {
        history.completeSessionEdit(accepted: accepted, outcome: outcome, completion: completion)
      } else {
        completion(accepted)
      }
    })
  }
}
