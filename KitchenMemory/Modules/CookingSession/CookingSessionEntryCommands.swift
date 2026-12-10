// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

@MainActor
extension CookingSessionPresentationModel {
  func updateCurrentEntryDraft(text: String, target: SessionProgressTarget?) {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish else { return }
    replaceDraft(CookingSessionEntryDraft(sessionID: session.id, text: text, target: target))
  }

  func discardCurrentEntryDraft() {
    guard let currentSessionID else { return }
    removeDraft(for: currentSessionID)
  }

  @discardableResult
  func submitCurrentEntryDraft(history: OrganizationHistoryPresentation? = nil,
                               completion: @escaping (Bool) -> Void = { _ in }) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish, let draft = currentEntryDraft, draft.isMeaningful else { return false }
    if let pending = pendingCommands.first(where: { command in
      guard command.sessionID == session.id, case .submitEntry = command else { return false }
      return true
    }) {
      retryPendingCommands()
      guard !pendingCommands.contains(pending),
            let accepted = sessions.first(where: { $0.id == session.id }) else { return false }
      return pending.hasAcceptedEntry(in: accepted)
    }
    if let history {
      let id = SessionEntry.ID()
      return submitHistoryEntry(.submit(id: id, text: draft.text, target: draft.target), in: session.id,
        history: history, publication: .submission(id, draft), completion: completion)
    }
    return submitCommand { .submitEntry(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now(),
      text: draft.text,
      target: draft.target
    ) }
  }

  @discardableResult
  func saveInlineEntry(
    _ edit: CookingSessionInlineEntryEdit, history: OrganizationHistoryPresentation? = nil,
    completion: @escaping (Bool) -> Void = { _ in }
  ) -> Bool {
    guard let session = currentSession, session.lifecycle == .active, !currentSessionHasPendingFinish,
          let current = session.entries.first(where: { $0.id == edit.entryID }) else { return false }
    guard edit.hasChanges else { completion(true); return true }
    let proposed = edit.displayed(over: current)
    return reviseEntry(proposed.id, text: proposed.text, target: proposed.target,
      history: history, completion: completion)
  }

  @discardableResult
  func reviseEntry(
    _ entryID: SessionEntry.ID,
    text: String,
    target: SessionProgressTarget?,
    history: OrganizationHistoryPresentation? = nil,
    completion: @escaping (Bool) -> Void = { _ in }
  ) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish, CookingSessionEntryDraft.isMeaningful(text),
          session.knowsEntry(entryID) else { return false }
    if let entry = session.entries.first(where: { $0.id == entryID }) {
      if entry.text.utf8.elementsEqual(text.utf8), entry.target == target { completion(true); return true }
      if let history {
        return submitHistoryEntry(.revise(entryID, text: text, target: target), in: session.id,
          history: history, completion: completion)
      }
    }
    let accepted = submitCommand { .reviseEntry(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now(),
      entryID: entryID,
      text: text,
      target: target
    ) }
    completion(accepted)
    return accepted
  }

  @discardableResult
  func retargetEntry(_ entryID: SessionEntry.ID, to target: SessionProgressTarget?,
                     history: OrganizationHistoryPresentation? = nil) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish,
          let entry = session.entries.first(where: { $0.id == entryID }) else { return false }
    if entry.target == target { return true }
    if let history { return submitHistoryEntry(.retarget(entryID, target: target), in: session.id, history: history) }
    return submitCommand { .retargetEntry(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now(),
      entryID: entryID,
      target: target
    ) }
  }

  @discardableResult
  func withdrawEntry(_ entryID: SessionEntry.ID, history: OrganizationHistoryPresentation? = nil) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish, session.knowsEntry(entryID) else { return false }
    if let history, session.entries.contains(where: { $0.id == entryID }) {
      return submitHistoryEntry(.withdraw(entryID), in: session.id, history: history)
    }
    return submitCommand { .withdrawEntry(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now(),
      entryID: entryID
    ) }
  }

  @discardableResult
  func setOutcome(_ outcome: SessionOutcome, history: OrganizationHistoryPresentation? = nil) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish else { return false }
    if let history, !session.hasOutcomeConflict {
      guard session.outcome != outcome else { return true }
      return delivery.submitHistoryOutcome(outcome, sessionID: session.id, history: history)
    }
    return submitCommand { .setOutcome(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now(),
      outcome: outcome
    ) }
  }

  @discardableResult
  func clearOutcome(history: OrganizationHistoryPresentation? = nil) -> Bool {
    guard let session = currentSession, session.lifecycle == .active,
          !currentSessionHasPendingFinish else { return false }
    if let history, !session.hasOutcomeConflict {
      guard session.outcome != nil else { return true }
      return delivery.submitHistoryOutcome(nil, sessionID: session.id, history: history)
    }
    guard session.outcome != nil || session.hasOutcomeConflict else { return false }
    return submitCommand { .clearOutcome(
      factID: SessionFact.ID(),
      sessionID: session.id,
      authoredAt: now()
    ) }
  }

  @discardableResult
  func finishDiscardingCurrentEntryDraft() -> Bool {
    guard !hasPendingDeliveryWork, !hasCurrentPhotoDraft else { return false }
    discardCurrentEntryDraft()
    return finishCurrentSession()
  }

  @discardableResult
  func submitCurrentEntryDraftAndFinish() -> Bool {
    guard !hasCurrentPhotoDraft, !currentSessionHasPendingFinish, submitCurrentEntryDraft(),
          currentEntryDraft?.isMeaningful != true else { return false }
    return finishCurrentSession()
  }

  @discardableResult
  func copyCurrentEntryDraftAndFinish(using copy: (String) -> Bool) -> Bool {
    guard !hasPendingDeliveryWork, !hasCurrentPhotoDraft else { return false }
    guard let draft = currentEntryDraft, copy(draft.text) else {
      present(.clipboard)
      return false
    }
    return finishDiscardingCurrentEntryDraft()
  }

  private var hasCurrentPhotoDraft: Bool {
    delivery.photoBatches.contains { $0.sessionID == currentSessionID }
  }

  func discardDetachedEntryDraft() {
    guard let detachedEntryDraft else { return }
    removeDraft(for: detachedEntryDraft.sessionID)
  }

  @discardableResult
  func copyAndDiscardDetachedEntryDraft(using copy: (String) -> Bool) -> Bool {
    guard let draft = detachedEntryDraft, copy(draft.text) else {
      present(.clipboard)
      return false
    }
    discardDetachedEntryDraft()
    return true
  }

  @discardableResult
  func continueDetachedEntryDraft() -> Bool {
    guard let draft = detachedEntryDraft else { return false }
    return submitCommand { .continueSession(
      sessionID: CookingSession.ID(),
      sourceSessionID: draft.sessionID,
      startedAt: now()
    ) }
  }
}

private extension CookingSessionProjection {
  func knowsEntry(_ entryID: SessionEntry.ID) -> Bool {
    entries.contains(where: { $0.id == entryID }) || conflicts.contains { conflict in
      guard case let .entry(conflictedID, _, _) = conflict else { return false }
      return conflictedID == entryID
    }
  }

  var hasOutcomeConflict: Bool {
    conflicts.contains { conflict in
      if case .outcome = conflict { return true }
      return false
    }
  }
}
