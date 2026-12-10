// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit

/// Distinguishes retryable attention from outcomes that retire a local command.
///
/// A Finished source makes the intention impossible; changed consent frontiers
/// require a new explicit decision. Neither case means acceptance. Keeping this
/// classification separate lets delivery retire identities while presentation
/// preserves authored Entry text and offers the next action.
enum PendingCookingSessionResolution {
  case accepted(CookingSessionProjection)
  case acceptedPhotoContinuationAwaitingFiles
  case rejectedByFinishedSource
  case retiredStaleConsent(CookingSessionAttention)
  case retiredCompletedRestore
  case attention(CookingSessionAttention)

  init(
    result: CookingSessionCommandResult,
    pending: PendingCookingSessionCommand
  ) {
    switch result {
    case let .accepted(session): self = .accepted(session)
    case let .attention(attention): self = Self.classify(attention, for: pending)
    }
  }

  private static func classify(_ attention: CookingSessionAttention, for pending: PendingCookingSessionCommand) -> Self {
    switch (attention, pending) {
    case (.commandNotAllowed(lifecycle: .finished), _):
      .rejectedByFinishedSource
    case (.restoreNotNeeded, .restore):
      .retiredCompletedRestore
    case (.competingDeletions, .restore), (.workingScaleConsentChanged, .replaceWorkingScale),
         (.photoConflictConsentChanged, .resolvePhotoConflict), (.commandNotAllowed, .resolvePhotoConflict),
         (.recovery, .resolveClosure), (.unavailable, .resolveClosure):
      .retiredStaleConsent(attention)
    case (.conflicts, .finish):
      // Finish checks for an exact accepted Closure before reporting conflicts.
      // This unaccepted intention cannot prevent the explicit choices it needs.
      .retiredStaleConsent(attention)
    default:
      .attention(attention)
    }
  }
}
