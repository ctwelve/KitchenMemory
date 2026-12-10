// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation

/// Owns device-local staging, ordered retry, and retirement. The existing store
/// provides its usual guarantees; this does not imply synchronized delivery or
/// stronger crash durability than UserDefaults offers.
///
/// ``CookingSessionPresentationModel`` invokes this owner from user actions,
/// first load, explicit retry, and external-store refresh. Commands are stored
/// with final identities before submission; accepted Entry draft effects are
/// stored before retirement. These steps permit the same intention to be retried
/// if service acceptance succeeds before local retirement is recorded.
@MainActor
@Observable
final class CookingSessionDelivery {
  @ObservationIgnored private var historyTask: Task<Void, Never>?
  var historyInFlight = false
  @ObservationIgnored var pendingHistorySessions: () -> Set<CookingSession.ID> = { [] }
  @ObservationIgnored var otherHistoryDeliveryInFlight: () -> Bool = { false }
  @ObservationIgnored var didChange: () -> Void = {}
  @ObservationIgnored var historyRecoveryUnavailable: () -> Bool = { false }
  @ObservationIgnored var retryRetainedHistory: () -> Void = {}
  @ObservationIgnored var discardRetainedHistory: () -> Void = {}
  @ObservationIgnored var photoDeliveryDidChange: () -> Void = {}
  var photoImportTokens: [CookingSession.ID: UUID] = [:]
  var canDiscardRetainedHistory = false

  /// Serializes progress with the existing FIFO. The history host retains its
  /// frozen command in the durable sidecar before crossing domain acceptance.
  func submitHistoryProgress(_ progress: SessionProgress, sessionID: CookingSession.ID,
                             history: OrganizationHistoryPresentation, completion: @escaping (Bool) -> Void) -> Bool {
    submitHistory({ await history.progress(sessionID, to: progress) }, completion: completion)
  }

  func submitHistoryScale(_ scale: SessionWorkingScale, sessionID: CookingSession.ID,
                          history: OrganizationHistoryPresentation) -> Bool {
    submitHistory({ await history.scale(sessionID, to: scale) }, completion: { _ in })
  }

  func submitHistoryOutcome(_ outcome: SessionOutcome?, sessionID: CookingSession.ID,
                            history: OrganizationHistoryPresentation) -> Bool {
    submitHistory({ await history.outcome(sessionID, to: outcome) }, completion: { _ in })
  }

  func submitHistory(_ operation: @escaping @MainActor () async -> Bool,
                     publication: CookingSessionHistoryPublication? = nil,
                     completion: @escaping (Bool) -> Void) -> Bool {
    guard !historyRecoveryUnavailable(), !historyInFlight, !otherHistoryDeliveryInFlight(),
          outbox.isEmpty, pendingHistorySessions().isEmpty, !hasApprovedPhotoWork,
          pendingHistoryPublication == nil else {
      return false
    }
    pendingHistoryPublication = publication
    store.pendingHistoryPublication = publication
    historyInFlight = true
    didChange()
    historyTask = Task {
      let accepted = await operation()
      historyInFlight = false
      completion(accepted)
      didChange()
      historyTask = nil
    }
    return true
  }

  func waitForHistoryDelivery() async { await historyTask?.value }

  private(set) var pendingHistoryPublication: CookingSessionHistoryPublication?

  enum Failure {
    case command(CookingSessionLogicError)
    case componentStart(RecipeComponentError)
    case attention(CookingSessionAttention)
    case unavailable
  }

  enum Event {
    case resolved(PendingCookingSessionCommand, PendingCookingSessionResolution)
    case waitingComponentStart(CookingSession.ID)
    case failed(PendingCookingSessionCommand?, Failure)
  }

  struct Report {
    let requested: PendingCookingSessionCommand?
    let events: [Event]

    var wasAccepted: Bool {
      events.contains {
        guard case .resolved(let command, .accepted(let session)) = $0 else { return false }
        return command == requested && command.hasAcceptedEntry(in: session)
      }
    }

    var completedRestore: Bool {
      events.contains {
        guard case .resolved(let command, .retiredCompletedRestore) = $0 else { return false }
        return command == requested
      }
    }
  }

  let service: any CookingSessionServing
  private let store: any CookingSessionPresentationStoring
  let photoStore: SessionPhotoStagingStore?
  var photoBatches: [StagedSessionPhotoBatch] = []
  var photoDeliveryFailed = false
  private var outbox: CookingSessionOutbox
  private(set) var waitingComponentStarts: [PendingCookingSessionCommand]
  private(set) var entryDrafts: [CookingSessionEntryDraft]

  init(service: any CookingSessionServing, store: any CookingSessionPresentationStoring,
       photoStore: SessionPhotoStagingStore? = nil) {
    self.service = service
    self.store = store
    self.photoStore = photoStore
    let state = store.deliveryState
    outbox = CookingSessionOutbox(persistedCommands: state.pendingCommands)
    waitingComponentStarts = state.waitingComponentStarts
    entryDrafts = store.entryDrafts
    pendingHistoryPublication = store.pendingHistoryPublication
    reloadPhotoStaging()
  }

  var pendingCommands: [PendingCookingSessionCommand] { outbox.commands }

  /// Prepare ordinary commands only after earlier work is retired. In
  /// particular, restore consent must observe the post-retry deletion frontier.
  func submit(_ makeCommand: () throws -> PendingCookingSessionCommand?) -> Report {
    guard !historyRecoveryUnavailable(), !historyInFlight, !otherHistoryDeliveryInFlight(),
          pendingHistoryPublication == nil, pendingHistorySessions().isEmpty else {
      return Report(requested: nil, events: [])
    }
    defer { didChange() }
    var events = retry()
    guard outbox.isEmpty, !hasApprovedPhotoWork else { return Report(requested: nil, events: events) }
    do {
      guard let command = try makeCommand() else { return Report(requested: nil, events: events) }
      outbox.enqueue(command)
      // Keep the parked record through pre-write admission. Both records are
      // stored together so relaunch can tell whether another chooser must park.
      persistCommands()
      events += retry()
      return Report(requested: command, events: events)
    } catch {
      events.append(.failed(nil, .unavailable))
    }
    return Report(requested: nil, events: events)
  }

  /// Progress and scale may queue behind activity for the same Session, but
  /// cannot overtake ordinary commands or activity for another Session.
  func submitIndependent(_ command: PendingCookingSessionCommand) -> Report {
    guard !historyRecoveryUnavailable(), !historyInFlight, !otherHistoryDeliveryInFlight(),
          pendingHistoryPublication == nil, !hasApprovedPhotoWork,
          !pendingHistorySessions().contains(command.sessionID) else {
      return Report(requested: command, events: [])
    }
    defer { didChange() }
    guard command.isIndependentActivity(for: command.sessionID),
          outbox.allSatisfy({ $0.isIndependentActivity(for: command.sessionID) }) else {
      return Report(requested: command, events: [])
    }
    outbox.enqueue(command)
    persistCommands()
    return Report(requested: command, events: retry())
  }

  func cancelWaitingComponentStart(_ id: CookingSession.ID) {
    guard !outbox.commands.contains(where: { $0.sessionID == id }),
          removeWaitingStart(id) else { return }
    persistCommands()
    didChange()
  }

  /// Drains the FIFO until the first unresolved result, preserving exact identities.
  ///
  /// Acceptance applies draft effects before removing the head. Terminal
  /// classifications also retire the head. A Start blocked before a root write
  /// waits for an explicit retry. Uncertain results stay in order at the head.
  /// Returned events let presentation choose dialogs and navigation.
  func retry() -> [Event] {
    guard !historyRecoveryUnavailable(), !historyInFlight, !otherHistoryDeliveryInFlight() else { return [] }
    defer { didChange() }
    var events: [Event] = []
    while let pending = outbox.head {
      guard !pendingHistorySessions().contains(pending.sessionID) else { return events }
      do {
        let result = try pending.perform(using: service)
        let resolution = PendingCookingSessionResolution(result: result, pending: pending)
        if case .attention(let attention) = resolution {
          retireWaitingStartAfterUncertainDelivery(pending)
          events.append(.failed(pending, .attention(attention)))
          return events
        }
        // Navigation happens later in the report consumer. A window veto there
        // cannot roll back acceptance or put this retired identity back in the FIFO.
        let applied = applyAcceptanceEffects(resolution, for: pending)
        if case .start = pending { _ = removeWaitingStart(pending.sessionID) }
        outbox.retireHead()
        persistCommands()
        events.append(.resolved(pending, applied))
      } catch let error as RecipeComponentError {
        guard let event = retireStartBeforeWrite(pending, after: error) else {
          events.append(.failed(pending, .unavailable))
          return events
        }
        events.append(event)
      } catch let error as CookingSessionLogicError {
        if case .start = pending, error.isMissingSessionStartContent {
          // Retained-root lookup has already succeeded. These failures prove
          // admission never attempted a write, even after a parked Start was retried.
          outbox.retireHead()
          _ = removeWaitingStart(pending.sessionID)
          waitingComponentStarts.append(pending)
          persistCommands()
          events.append(.waitingComponentStart(pending.sessionID))
          continue
        }
        retireWaitingStartAfterUncertainDelivery(pending)
        events.append(.failed(pending, .command(error)))
        return events
      } catch {
        retireWaitingStartAfterUncertainDelivery(pending)
        events.append(.failed(pending, .unavailable))
        return events
      }
    }
    retryApprovedPhotoWork()
    return events
  }

  func replaceDraft(_ draft: CookingSessionEntryDraft) {
    entryDrafts.removeAll { $0.sessionID == draft.sessionID }
    entryDrafts.append(draft)
    store.entryDrafts = entryDrafts
  }

  /// Uses accepted Fact/disposition identity and not visibility or matching text
  /// alone. A newer draft survives recovery of an earlier deliberate submission.
  func retireHistoryPublication() throws -> CookingSessionHistoryPublication? {
    guard !historyInFlight, !historyRecoveryUnavailable(), let publication = pendingHistoryPublication
    else { return nil }
    let accepted: Bool
    switch publication {
    case let .submission(id, draft):
      accepted = try service.acceptedHistoryEntrySubmission(id, sessionID: draft.sessionID,
        text: draft.text, target: draft.target)
      if accepted, let current = entryDrafts.first(where: { $0.sessionID == draft.sessionID }),
         current.text.utf8.elementsEqual(draft.text.utf8), current.target == draft.target {
        removeDraft(for: draft.sessionID)
      }
    case let .disposition(id, sessionID, deleting, observed):
      accepted = try service.acceptedHistoryDisposition(id, sessionID: sessionID, deleting: deleting,
        observedDeletionIDs: observed)
    }
    if accepted || !pendingHistorySessions().contains(publication.sessionID) {
      pendingHistoryPublication = nil
      store.pendingHistoryPublication = nil
    }
    return accepted ? publication : nil
  }

  func removeDraft(for sessionID: CookingSession.ID) {
    entryDrafts.removeAll { $0.sessionID == sessionID }
    store.entryDrafts = entryDrafts
  }

  /// Called only after local cleanup and the durable Kitchen reset succeed.
  /// No disk read here may resurrect work from the retired library.
  func reset() {
    store.clear()
    outbox = CookingSessionOutbox(persistedCommands: [])
    waitingComponentStarts = []
    entryDrafts = []
    pendingHistoryPublication = nil
    photoImportTokens.removeAll()
    photoBatches = []
    photoDeliveryFailed = false
  }

  private func retireStartBeforeWrite(_ command: PendingCookingSessionCommand, after error: RecipeComponentError)
    -> Event? {
    guard case .start = command else { return nil }
    // Start checks retained evidence first. A component error is a refusal before an attempted root write.
    outbox.retireHead()
    let wasParked = removeWaitingStart(command.sessionID)
    defer { persistCommands() }
    if error.isMissingSessionStartContent {
      waitingComponentStarts.append(command)
      return .waitingComponentStart(command.sessionID)
    }
    if case .workingScalesRequired = error, wasParked {
      waitingComponentStarts.append(command)
    }
    return .failed(command, .componentStart(error))
  }

  private func removeWaitingStart(_ id: CookingSession.ID) -> Bool {
    let count = waitingComponentStarts.count
    waitingComponentStarts.removeAll { $0.sessionID == id }
    return waitingComponentStarts.count != count
  }

  private func retireWaitingStartAfterUncertainDelivery(_ command: PendingCookingSessionCommand) {
    if case .start = command, removeWaitingStart(command.sessionID) { persistCommands() }
  }

  private func persistCommands() {
    store.deliveryState = .init(pendingCommands: outbox.commands, waitingComponentStarts: waitingComponentStarts)
  }
}

private extension CookingSessionDelivery {
  func applyAcceptanceEffects(_ resolution: PendingCookingSessionResolution,
                              for pending: PendingCookingSessionCommand) -> PendingCookingSessionResolution {
    guard case let .accepted(session) = resolution else { return resolution }
    applyDraftAcceptance(for: pending, session: session)
    guard case let .continueSessionWithPhotos(_, transfer) = pending else { return resolution }
    do {
      try completePhotoTransfer(transfer, into: session)
      return resolution
    } catch {
      return .acceptedPhotoContinuationAwaitingFiles
    }
  }

  func applyDraftAcceptance(for pending: PendingCookingSessionCommand, session: CookingSessionProjection) {
    switch pending {
    case let .submitEntry(_, sessionID, _, text, target):
      guard pending.hasAcceptedEntry(in: session),
            let draft = entryDrafts.first(where: { $0.sessionID == sessionID }),
            draft.text == text, draft.target == target else { return }
      removeDraft(for: sessionID)
    case let .continueSession(_, sourceID, _), let .continueSessionWithPhotos(sourceID, _):
      let destinationID = pending.sessionID
      guard let draft = entryDrafts.first(where: { $0.sessionID == sourceID }) else { return }
      let target = draft.target.flatMap { sourceTarget in
        session.snapshot.continuationBaseline?.targetMappings.first {
          $0.sourceTarget == sourceTarget
        }?.target
      }
      entryDrafts.removeAll { $0.sessionID == sourceID || $0.sessionID == destinationID }
      entryDrafts.append(.init(sessionID: destinationID, text: draft.text, target: target))
      store.entryDrafts = entryDrafts
    case .start, .stop, .resume, .progress, .replaceWorkingScale, .reviseEntry,
         .retargetEntry, .withdrawEntry, .revisePhoto, .withdrawPhoto, .resolvePhotoConflict,
         .setOutcome, .clearOutcome, .finish,
         .delete, .restore, .resolveClosure:
      break
    }
  }
}

extension PendingCookingSessionCommand {
  /// Entry acceptance must include the exact authored fact, not merely a Session read.
  func hasAcceptedEntry(in session: CookingSessionProjection) -> Bool {
    guard case let .submitEntry(factID, sessionID, _, text, target) = self else { return true }
    return session.id == sessionID && session.entries.contains {
      $0.id.rawValue == factID.rawValue && $0.text == text && $0.target == target
    }
  }
}
