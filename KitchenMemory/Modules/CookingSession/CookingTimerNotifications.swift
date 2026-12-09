// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import UserNotifications

/// Standard on-device alerts. No timer or notification depends on APNs or a widget.
@MainActor
final class CookingTimerNotifications: NSObject, CookingTimerAlerting, UNUserNotificationCenterDelegate {
  private let center: UNUserNotificationCenter
  private static let prefix = "KitchenMemory.cookingTimer."
  private static let deadlineKey = "CookingTimerDeadline"

  init(center: UNUserNotificationCenter = .current()) {
    self.center = center
    super.init()
    center.delegate = self
  }

  func access() async -> CookingTimerAlertAccess {
    let settings = await center.notificationSettings()
    switch settings.authorizationStatus {
    case .notDetermined: return .needsPermission
    case .denied: return .denied
    case .authorized:
      return settings.alertSetting == .enabled && settings.soundSetting == .enabled ? .available : .quiet
    case .provisional: return .quiet
    default: return .denied
    }
  }

  func requestAccess() async throws {
    _ = try await center.requestAuthorization(options: [.alert, .sound])
  }

  func reconcile(_ desired: [CookingTimerAlertRequest], now: Date) async throws {
    let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }
    let expected = Dictionary(uniqueKeysWithValues: desired.map { (Self.identifier($0.id), $0) })
    let expired = pending.filter { expected[$0.identifier] == nil }.map(\.identifier)
    if !expired.isEmpty { center.removePendingNotificationRequests(withIdentifiers: expired) }

    let retained = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
    var failure: (any Error)?
    for request in desired.sorted(by: { $0.deadline < $1.deadline }) {
      let identifier = Self.identifier(request.id)
      let stamp = request.deadline.timeIntervalSinceReferenceDate
      guard retained[identifier]?.content.userInfo[Self.deadlineKey] as? Double != stamp else { continue }
      let remaining = request.deadline.timeIntervalSince(max(now, Date.now))
      guard remaining > 0 else { continue }
      let content = UNMutableNotificationContent()
      // Authored timer and recipe names remain inside Kitchen Memory, never on a lock screen alert.
      content.title = String(localized: .sessionTimerFinishedAlertTitle)
      content.sound = .default
      content.userInfo[Self.deadlineKey] = stamp
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, remaining), repeats: false)
      do {
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
      } catch {
        failure = error
      }
    }
    if let failure { throw failure }
  }

  func remove(_ ids: Set<UUID>) {
    let identifiers = ids.map(Self.identifier)
    center.removePendingNotificationRequests(withIdentifiers: identifiers)
    center.removeDeliveredNotifications(withIdentifiers: identifiers)
  }

  private static func identifier(_ id: UUID) -> String {
    prefix + id.uuidString
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    notification.request.identifier.hasPrefix("KitchenMemory.cookingTimer.") ? [.banner, .list, .sound] : []
  }
}

extension CookingTimers {
  static func applicationStore(inMemory: Bool) -> CookingTimers {
    if inMemory {
      return CookingTimers(store: VolatileCookingTimerStore(), alerts: InertCookingTimerAlerts())
    }
    let file = URL.applicationSupportDirectory.appending(path: "CookingTimers", directoryHint: .isDirectory)
      .appending(path: "Current.json", directoryHint: .notDirectory)
    return CookingTimers(store: CookingTimerFileStore(file: file), alerts: CookingTimerNotifications())
  }
}
