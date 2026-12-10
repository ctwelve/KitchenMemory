// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// Device-local, unsubmitted Session Entry text. A draft is presentation state,
/// not Cooking Session evidence, and therefore never enters the command outbox.
struct CookingSessionEntryDraft: Codable, Equatable {
  let sessionID: CookingSession.ID
  var text: String
  var target: SessionProgressTarget?

  var isMeaningful: Bool {
    Self.isMeaningful(text)
  }

  static func isMeaningful(_ text: String) -> Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

/// Presentation effects of ordinary history-backed delivery only. The durable
/// history owner, not this marker, retains the exact domain command and retries it.
enum CookingSessionHistoryPublication: Codable, Equatable {
  case submission(SessionEntry.ID, CookingSessionEntryDraft)
  case disposition(UUID, CookingSession.ID, deleting: Bool, observed: [SessionDeletion.ID])

  var sessionID: CookingSession.ID {
    switch self {
    case let .submission(_, draft): draft.sessionID
    case let .disposition(_, sessionID, _, _): sessionID
    }
  }
}

/// Device-local timing used only to offer a stale-Session presentation nudge.
/// It is never synchronized and never contributes Cooking Session evidence.
struct CookingSessionVisit: Codable, Equatable {
  let sessionID: CookingSession.ID
  var lastVisitedAt: Date
  var dismissedStaleNudge: Bool
}

/// One presentation-accepted Session intention retained until Logic confirms
/// that its evidence is locally durable.
enum PendingCookingSessionCommand: Codable, Equatable {
  case start(
    sessionID: CookingSession.ID,
    recipeID: Recipe.ID,
    revisionID: RecipeRevision.ID,
    startedAt: Date,
    workingRatios: [RecipeComponentWorkingRatio]? = nil
  )
  case stop(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date)
  case resume(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date)
  case progress(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    progress: SessionProgress
  )
  case replaceWorkingScale(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    scale: SessionWorkingScale,
    observedConflict: [SessionFact.ID]? = nil
  )
  case submitEntry(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    text: String,
    target: SessionProgressTarget?
  )
  case reviseEntry(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    entryID: SessionEntry.ID,
    text: String,
    target: SessionProgressTarget?
  )
  case retargetEntry(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    entryID: SessionEntry.ID,
    target: SessionProgressTarget?
  )
  case withdrawEntry(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    entryID: SessionEntry.ID
  )
  case revisePhoto(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date,
                   photoID: SessionPhoto.ID, caption: String?, target: SessionProgressTarget?)
  case withdrawPhoto(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date,
                     photoID: SessionPhoto.ID)
  case resolvePhotoConflict(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date,
                            resolution: SessionPhotoConflictResolution)
  case setOutcome(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    outcome: SessionOutcome
  )
  case clearOutcome(factID: SessionFact.ID, sessionID: CookingSession.ID, authoredAt: Date)
  case finish(closureID: SessionClosure.ID, sessionID: CookingSession.ID, finishedAt: Date)
  case delete(
    deletionID: SessionDeletion.ID,
    sessionID: CookingSession.ID,
    deletedAt: Date
  )
  case restore(
    commandID: RestoreCookingSessionIntention.ID,
    sessionID: CookingSession.ID,
    restoredAt: Date,
    observedDeletionIDs: [SessionDeletion.ID]
  )
  case resolveClosure(
    factID: SessionFact.ID,
    sessionID: CookingSession.ID,
    authoredAt: Date,
    selectedClosureID: SessionClosure.ID,
    observedClosureIDs: [SessionClosure.ID]
  )
  case continueSession(
    sessionID: CookingSession.ID,
    sourceSessionID: CookingSession.ID,
    startedAt: Date
  )
  case continueSessionWithPhotos(sourceSessionID: CookingSession.ID, transfer: StagedSessionPhotoTransfer)

  var sessionID: CookingSession.ID {
    switch self {
    case let .start(sessionID, _, _, _, _),
         let .stop(_, sessionID, _),
         let .resume(_, sessionID, _),
         let .progress(_, sessionID, _, _),
         let .replaceWorkingScale(_, sessionID, _, _, _),
         let .submitEntry(_, sessionID, _, _, _),
         let .reviseEntry(_, sessionID, _, _, _, _),
         let .retargetEntry(_, sessionID, _, _, _),
         let .withdrawEntry(_, sessionID, _, _),
         let .revisePhoto(_, sessionID, _, _, _, _),
         let .withdrawPhoto(_, sessionID, _, _),
         let .resolvePhotoConflict(_, sessionID, _, _),
         let .setOutcome(_, sessionID, _, _),
         let .clearOutcome(_, sessionID, _),
         let .finish(_, sessionID, _),
         let .delete(_, sessionID, _),
         let .restore(_, sessionID, _, _),
         let .resolveClosure(_, sessionID, _, _, _),
         let .continueSession(sessionID, _, _):
      sessionID
    case let .continueSessionWithPhotos(_, transfer):
      transfer.destinationSessionID
    }
  }

  func isIndependentActivity(for sessionID: CookingSession.ID) -> Bool {
    guard self.sessionID == sessionID else { return false }
    switch self {
    case .progress, .replaceWorkingScale:
      return true
    case .start, .stop, .resume, .submitEntry, .reviseEntry, .retargetEntry,
         .withdrawEntry, .revisePhoto, .withdrawPhoto, .resolvePhotoConflict, .setOutcome, .clearOutcome,
         .finish, .delete, .restore,
         .resolveClosure, .continueSession, .continueSessionWithPhotos:
      return false
    }
  }
}

/// Device-local presentation state. These values deliberately use ordinary
/// UserDefaults and never the personal iCloud preference transport.
@MainActor
final class DefaultsCookingSessionPresentationStore: CookingSessionPresentationStoring {
  static let currentSessionIDKey = "cookingSessions.currentSessionID"
  static let pendingCommandKey = "cookingSessions.pendingCommand"
  static let pendingHistoryPublicationKey = "cookingSessions.pendingHistoryPublication"
  static let entryDraftsKey = "cookingSessions.entryDrafts"
  static let sessionVisitsKey = "cookingSessions.sessionVisits"

  let defaults: UserDefaults
  private let namespace: String?
  private let encoder = PropertyListEncoder()
  private let decoder = PropertyListDecoder()

  init(defaults: UserDefaults = .standard, namespace: String? = nil) {
    self.defaults = defaults
    self.namespace = namespace
  }

  func storageKey(_ key: String) -> String {
    namespace.map { "\($0).\(key)" } ?? key
  }

  var currentSessionID: CookingSession.ID? {
    get {
      guard let value = defaults.string(forKey: storageKey(Self.currentSessionIDKey)),
            let identifier = UUID(uuidString: value) else { return nil }
      return CookingSession.ID(rawValue: identifier)
    }
    set {
      defaults.set(newValue?.rawValue.uuidString, forKey: storageKey(Self.currentSessionIDKey))
    }
  }

  var deliveryState: CookingSessionDeliveryState {
    get {
      guard let data = defaults.data(forKey: storageKey(Self.pendingCommandKey)) else { return .init() }
      if let state = try? decoder.decode(CookingSessionDeliveryState.self, from: data) {
        return state
      }
      if let commands = try? decoder.decode([PendingCookingSessionCommand].self, from: data) {
        return .init(pendingCommands: commands)
      }
      // Slice 14 stored one enum value at this key. Decode it as a one-item
      // outbox so an accepted intention is not lost during the Slice 15 upgrade.
      return (try? decoder.decode(PendingCookingSessionCommand.self, from: data)).map {
        .init(pendingCommands: [$0])
      } ?? .init()
    }
    set {
      let key = storageKey(Self.pendingCommandKey)
      guard !newValue.pendingCommands.isEmpty || !newValue.waitingComponentStarts.isEmpty else {
        defaults.removeObject(forKey: key)
        return
      }
      guard let data = try? encoder.encode(newValue) else {
        preconditionFailure("Pending Cooking Session commands must remain encodable")
      }
      defaults.set(data, forKey: key)
    }
  }

  var entryDrafts: [CookingSessionEntryDraft] {
    get {
      guard let data = defaults.data(forKey: storageKey(Self.entryDraftsKey)) else { return [] }
      return (try? decoder.decode([CookingSessionEntryDraft].self, from: data)) ?? []
    }
    set {
      let key = storageKey(Self.entryDraftsKey)
      guard !newValue.isEmpty else {
        defaults.removeObject(forKey: key)
        return
      }
      guard let data = try? encoder.encode(newValue) else {
        preconditionFailure("Cooking Session Entry drafts must remain encodable")
      }
      defaults.set(data, forKey: key)
    }
  }

  var pendingHistoryPublication: CookingSessionHistoryPublication? {
    get {
      defaults.data(forKey: storageKey(Self.pendingHistoryPublicationKey)).flatMap {
        try? decoder.decode(CookingSessionHistoryPublication.self, from: $0)
      }
    }
    set {
      let key = storageKey(Self.pendingHistoryPublicationKey)
      guard let newValue else {
        defaults.removeObject(forKey: key)
        return
      }
      guard let data = try? encoder.encode(newValue) else {
        preconditionFailure("Cooking Session history publication must remain encodable")
      }
      defaults.set(data, forKey: key)
    }
  }

  var sessionVisits: [CookingSessionVisit] {
    get {
      guard let data = defaults.data(forKey: storageKey(Self.sessionVisitsKey)) else { return [] }
      return (try? decoder.decode([CookingSessionVisit].self, from: data)) ?? []
    }
    set {
      let key = storageKey(Self.sessionVisitsKey)
      guard !newValue.isEmpty else {
        defaults.removeObject(forKey: key)
        return
      }
      guard let data = try? encoder.encode(newValue) else {
        preconditionFailure("Cooking Session visits must remain encodable")
      }
      defaults.set(data, forKey: key)
    }
  }
}

@MainActor
final class VolatileCookingSessionPresentationStore: CookingSessionPresentationStoring {
  var currentSessionID: CookingSession.ID?
  var deliveryState = CookingSessionDeliveryState()
  var pendingHistoryPublication: CookingSessionHistoryPublication?
  var entryDrafts: [CookingSessionEntryDraft] = []
  var sessionVisits: [CookingSessionVisit] = []
  var readingPreferences: [CookingSessionReadingPreference] = []
}
