// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import Observation

/// A device-local timer is not a Cooking Session Fact, Entry, or instruction change.
nonisolated struct CookingTimer: Codable, Equatable, Identifiable, Sendable {
  enum State: Codable, Equatable, Sendable {
    case running(until: Date)
    case paused(remaining: TimeInterval)
  }

  enum Status: Equatable, Sendable {
    case running(TimeInterval)
    case paused(TimeInterval)
    case elapsed(TimeInterval)
  }

  let id: UUID
  let sessionID: UUID
  let instructionID: UUID?
  let name: String
  let originalDuration: Int
  var state: State

  func status(at now: Date) -> Status {
    switch state {
    case let .running(deadline):
      let remaining = deadline.timeIntervalSince(now)
      return remaining > 0 ? .running(remaining) : .elapsed(-remaining)
    case let .paused(remaining):
      return .paused(remaining)
    }
  }

  var isValid: Bool {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          (1...Int(Int32.max)).contains(originalDuration) else { return false }
    switch state {
    case let .running(until):
      return abs(until.timeIntervalSinceReferenceDate) < Double(Int64.max / 2)
    case let .paused(remaining):
      return remaining > 0 && remaining < Double(Int64.max / 2)
    }
  }
}

nonisolated enum CookingTimerAlertAccess: Equatable, Sendable {
  case unknown
  case needsPermission
  case denied
  case quiet
  case available

  var canSchedule: Bool { self == .quiet || self == .available }
}

nonisolated struct CookingTimerAlertRequest: Equatable, Sendable {
  let id: UUID
  let deadline: Date
}

@MainActor protocol CookingTimerAlerting {
  func access() async -> CookingTimerAlertAccess
  func requestAccess() async throws
  func reconcile(_ desired: [CookingTimerAlertRequest], now: Date) async throws
  func remove(_ ids: Set<UUID>)
}

@MainActor protocol CookingTimerStoring {
  func load() throws -> [CookingTimer]
  func save(_ timers: [CookingTimer]) throws
}

/// One app-owned collection across windows. File acceptance precedes alert side effects.
@MainActor @Observable
final class CookingTimers {
  private(set) var timers: [CookingTimer] = []
  private(set) var storageFailed = false
  private(set) var alertFailed = false
  private(set) var alertAccess: CookingTimerAlertAccess = .unknown
  @ObservationIgnored private let store: any CookingTimerStoring
  @ObservationIgnored private let alerts: any CookingTimerAlerting
  @ObservationIgnored private let clock: () -> Date
  @ObservationIgnored private var readFailed = false
  @ObservationIgnored private var alertWork: Task<Void, Never>?
  @ObservationIgnored private var needsReconciliation = false
  @ObservationIgnored private var announced: [UUID: Date] = [:]

  init(store: any CookingTimerStoring, alerts: any CookingTimerAlerting, clock: @escaping () -> Date = Date.init) {
    self.store = store
    self.alerts = alerts
    self.clock = clock
    load()
  }

  var storageNeedsRecovery: Bool { readFailed }

  func reloadAfterFailure() {
    if readFailed { load() }
  }

  private func load() {
    do {
      timers = try store.load()
      readFailed = false
      storageFailed = false
    } catch {
      readFailed = true
      storageFailed = true
    }
  }

  @discardableResult
  func start(name: String, duration: Int, sessionID: UUID, instructionID: UUID?, now: Date = .now) -> UUID? {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, (1...Int(Int32.max)).contains(duration) else { return nil }
    let timer = CookingTimer(
      id: UUID(), sessionID: sessionID, instructionID: instructionID, name: name,
      originalDuration: duration, state: .running(until: now.addingTimeInterval(Double(duration)))
    )
    return accept(timers + [timer]) ? timer.id : nil
  }

  @discardableResult
  func pause(_ id: UUID, now: Date = .now) -> Bool {
    change(id) { timer in
      guard case let .running(remaining) = timer.status(at: now) else { return false }
      timer.state = .paused(remaining: remaining)
      return true
    }
  }

  @discardableResult
  func resume(_ id: UUID, now: Date = .now) -> Bool {
    change(id) { timer in
      guard case let .paused(remaining) = timer.state else { return false }
      timer.state = .running(until: now.addingTimeInterval(remaining))
      return true
    }
  }

  @discardableResult
  func restart(_ id: UUID, now: Date = .now) -> Bool {
    change(id) {
      $0.state = .running(until: now.addingTimeInterval(Double($0.originalDuration)))
      return true
    }
  }

  @discardableResult
  func cancel(_ id: UUID) -> Bool {
    guard timers.contains(where: { $0.id == id }) else { return false }
    return accept(timers.filter { $0.id != id }, invalidateAlerts: [id])
  }

  func runningIDs(sessionID: UUID, now: Date = .now) -> Set<UUID> {
    Set(timers.compactMap { timer in
      guard timer.sessionID == sessionID, case .running = timer.status(at: now) else { return nil }
      return timer.id
    })
  }

  /// Only explicit local Finish consent calls this operation. No Session projection calls it.
  @discardableResult
  func cancelRunning(sessionID: UUID, now: Date = .now) -> Bool {
    let ids = runningIDs(sessionID: sessionID, now: now)
    guard !ids.isEmpty else { return !readFailed }
    return accept(timers.filter { !ids.contains($0.id) }, invalidateAlerts: ids)
  }

  /// Clears readable timer work without treating a failed read as an empty collection.
  @discardableResult
  func clear() -> Bool {
    accept([], invalidateAlerts: Set(timers.map(\.id)))
  }

  /// The authorized destructive reset may replace unreadable local timer work.
  /// A failed write must reach the library reset boundary before shared data is deleted.
  func resetForKitchenReset() throws {
    do {
      try store.save([])
    } catch {
      storageFailed = true
      throw error
    }
    let ids = Set(timers.map(\.id))
    timers = []
    announced = [:]
    readFailed = false
    storageFailed = false
    alerts.remove(ids)
    queueAlertReconciliation()
  }

  /// The status derives from the persisted deadline; expiry never writes Session evidence.
  func takeNewlyElapsed(now: Date = .now) -> [CookingTimer] {
    timers.filter { timer in
      guard case let .running(deadline) = timer.state, case .elapsed = timer.status(at: now),
            announced[timer.id] != deadline else { return false }
      announced[timer.id] = deadline
      return true
    }
  }

  func requestAlertAccess() async {
    do {
      try await alerts.requestAccess()
    } catch {
      alertFailed = true
      alertAccess = await alerts.access()
      return
    }
    await refreshAlerts()
  }

  func refreshAlerts() async {
    queueAlertReconciliation()
    await alertWork?.value
  }

  private func change(_ id: UUID, _ transform: (inout CookingTimer) -> Bool) -> Bool {
    guard let index = timers.firstIndex(where: { $0.id == id }) else { return false }
    var next = timers
    guard transform(&next[index]) else { return false }
    return accept(next, invalidateAlerts: [id])
  }

  private func accept(_ next: [CookingTimer], invalidateAlerts ids: Set<UUID> = []) -> Bool {
    guard !readFailed, next.allSatisfy(\.isValid) else { return false }
    do {
      try store.save(next)
      timers = next
      storageFailed = false
      for id in ids { announced[id] = nil }
      if !ids.isEmpty { alerts.remove(ids) }
      queueAlertReconciliation()
      return true
    } catch {
      storageFailed = true
      return false
    }
  }

  private func queueAlertReconciliation() {
    needsReconciliation = true
    guard alertWork == nil else { return }
    alertWork = Task { [weak self] in
      guard let self else { return }
      while needsReconciliation {
        needsReconciliation = false
        let access = await alerts.access()
        alertAccess = access
        // Never treat a corrupt or inaccessible timer file as a successful empty read.
        guard !readFailed else { continue }
        let current = clock()
        let desired = timers.compactMap { timer -> CookingTimerAlertRequest? in
          guard access.canSchedule, case let .running(deadline) = timer.state, deadline > current else { return nil }
          return CookingTimerAlertRequest(id: timer.id, deadline: deadline)
        }
        do {
          try await alerts.reconcile(desired, now: current)
          alertFailed = false
        } catch {
          alertFailed = true
        }
      }
      alertWork = nil
    }
  }
}
