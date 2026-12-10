// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit

/// One stored value keeps a Start's transition between waiting and delivery atomic.
struct CookingSessionDeliveryState: Codable {
  var pendingCommands: [PendingCookingSessionCommand] = []
  var waitingComponentStarts: [PendingCookingSessionCommand] = []
}

@MainActor
protocol CookingSessionPresentationStoring: AnyObject {
  var currentSessionID: CookingSession.ID? { get set }
  var deliveryState: CookingSessionDeliveryState { get set }
  var pendingHistoryPublication: CookingSessionHistoryPublication? { get set }
  var entryDrafts: [CookingSessionEntryDraft] { get set }
  var sessionVisits: [CookingSessionVisit] { get set }
  var readingPreferences: [CookingSessionReadingPreference] { get set }
  func clear()
}

extension CookingSessionPresentationStoring {
  var pendingCommands: [PendingCookingSessionCommand] {
    get { deliveryState.pendingCommands }
    set { deliveryState.pendingCommands = newValue }
  }

  func clear() {
    currentSessionID = nil
    deliveryState = .init()
    pendingHistoryPublication = nil
    entryDrafts = []
    sessionVisits = []
    readingPreferences = []
  }
}
