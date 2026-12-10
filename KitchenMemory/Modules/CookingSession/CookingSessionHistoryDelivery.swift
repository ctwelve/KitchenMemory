// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

@MainActor
extension OrganizationHistoryPresentation {
  func entry(_ sessionID: CookingSession.ID, operation: SessionEntryHistoryOperation,
             preparedEdit: RecipeOrganizationHistory.PreparedSessionEdit? = nil) async -> Bool {
    await submitHistoryChange { try await history.entry(sessionID, operation: operation, preparedEdit: preparedEdit) }
  }

  func disposition(_ sessionID: CookingSession.ID, deleting: Bool, observed: [SessionDeletion.ID], id: UUID)
    async -> Bool {
    await submitHistoryChange {
      try await history.disposition(sessionID, deleting: deleting, observedDeletionIDs: observed, intentionID: id)
    }
  }
}

@MainActor
extension CookingSessionPresentationModel {
  func submitHistoryEntry(
    _ operation: SessionEntryHistoryOperation, in sessionID: CookingSession.ID,
    history: OrganizationHistoryPresentation, publication: CookingSessionHistoryPublication? = nil,
    completion: @escaping (Bool) -> Void = { _ in }
  ) -> Bool {
    var outcome: RecipeOrganizationHistory.SessionEditOutcome?
    let preparedEdit: RecipeOrganizationHistory.PreparedSessionEdit? = if case .revise = operation {
      { outcome = $0 }
    } else { nil }
    return delivery.submitHistory({
      await history.entry(sessionID, operation: operation, preparedEdit: preparedEdit)
    }, publication: publication,
      completion: { [weak self] accepted in
      self?.reload(preservingNavigation: true)
      if case .revise = operation {
        history.completeSessionEdit(accepted: accepted, outcome: outcome, completion: completion)
      } else {
        completion(accepted)
      }
    })
  }

  func submitHistoryDisposition(_ sessionID: CookingSession.ID, deleting: Bool, observed: [SessionDeletion.ID],
                                history: OrganizationHistoryPresentation) -> Bool {
    let id = UUID()
    let publication = CookingSessionHistoryPublication.disposition(id, sessionID,
      deleting: deleting, observed: observed)
    return delivery.submitHistory({
      await history.disposition(sessionID, deleting: deleting, observed: observed, id: id)
    }, publication: publication, completion: { [weak self] accepted in
      guard let self else { return }
      self.reload(preservingNavigation: true)
      if !accepted, !deleting, let current = try? self.service.unresolvedDeletionIDs(for: sessionID),
         !current.isEmpty, current != observed {
        self.present(.attention(.competingDeletions(current)))
      }
    })
  }

  /// Compensation has no publication marker, so these ordinary navigation
  /// effects never run for Undo/Redo or for unrelated store refreshes.
  func applyAcceptedHistoryPublication() {
    do {
      guard case let .disposition(_, sessionID, deleting, _)? = try delivery.retireHistoryPublication() else { return }
      let previouslySelected = currentSessionID
      if !deleting || currentSessionID == nil || currentSessionID == sessionID {
        navigation.move(to: .deletedItems)
      }
      if currentSessionID != previouslySelected {
        isShowingEntryComposer = false
        entryComposerOrigin = nil
      }
    } catch { present(.read) }
  }

  var displayedSessionIsDeleted: Bool {
    guard let id = currentSessionID ?? observedFinishedSessionID else { return false }
    return deletedSessions.contains { $0.id == id }
  }
}
