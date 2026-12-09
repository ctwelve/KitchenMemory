// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

@MainActor
protocol CookingSessionServing {
  func history() throws -> CookingSessionHistoryRead
  func sessions() throws -> [SessionProjectionResult]
  func sessions(for recipeID: Recipe.ID) throws -> [SessionProjectionResult]
  func finishedSessions(limit: Int) throws -> [SessionProjectionResult]
  func unresolvedDeletionIDs(for sessionID: CookingSession.ID) throws -> [SessionDeletion.ID]
  func acceptedHistoryDisposition(_ id: UUID, sessionID: CookingSession.ID, deleting: Bool,
                                  observedDeletionIDs: [SessionDeletion.ID]) throws -> Bool
  func acceptedHistoryEntrySubmission(_ id: SessionEntry.ID, sessionID: CookingSession.ID,
                                      text: String, target: SessionProgressTarget?) throws -> Bool
  func start(_ intention: StartCookingSessionIntention) throws -> CookingSessionCommandResult
  func perform(_ intention: CookingSessionIntention) throws -> CookingSessionCommandResult
  func attachPhotos(_ inputs: [SessionPhotoInput], intention: SessionFactIntention)
    throws -> CookingSessionCommandResult
  func photoBytes(_ photo: SessionPhoto, sessionID: CookingSession.ID) throws -> Data?
  func revisePhoto(_ id: SessionPhoto.ID, caption: String?, target: SessionProgressTarget?,
                   intention: SessionFactIntention) throws -> CookingSessionCommandResult
  func withdrawPhoto(_ id: SessionPhoto.ID, intention: SessionFactIntention) throws -> CookingSessionCommandResult
}

@MainActor
extension CookingSessions: CookingSessionServing {}

@MainActor
extension CookingSessionServing {
  func attachPhotos(_ inputs: [SessionPhotoInput], intention: SessionFactIntention)
    throws -> CookingSessionCommandResult {
    throw CookingSessionLogicError.invalidIntention
  }

  func photoBytes(_ photo: SessionPhoto, sessionID: CookingSession.ID) throws -> Data? { nil }

  func revisePhoto(_ id: SessionPhoto.ID, caption: String?, target: SessionProgressTarget?,
                   intention: SessionFactIntention) throws -> CookingSessionCommandResult {
    throw CookingSessionLogicError.invalidIntention
  }

  func withdrawPhoto(_ id: SessionPhoto.ID, intention: SessionFactIntention) throws -> CookingSessionCommandResult {
    throw CookingSessionLogicError.invalidIntention
  }

  func acceptedHistoryDisposition(_ id: UUID, sessionID: CookingSession.ID, deleting: Bool,
                                  observedDeletionIDs: [SessionDeletion.ID]) throws -> Bool { false }

  func acceptedHistoryEntrySubmission(_ id: SessionEntry.ID, sessionID: CookingSession.ID,
                                      text: String, target: SessionProgressTarget?) throws -> Bool { false }

  func finishedSessions(limit: Int) throws -> [SessionProjectionResult] {
    guard limit > 0 else { return [] }
    return Array(try sessions().filter { result in
      guard case let .session(session) = result else { return false }
      return session.lifecycle == .finished
    }.prefix(limit))
  }
}
