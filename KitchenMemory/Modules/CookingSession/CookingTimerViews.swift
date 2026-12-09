// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Accessibility
import Foundation
import SwiftUI

private struct CookingTimersKey: EnvironmentKey {
  static let defaultValue: CookingTimers? = nil
}

extension EnvironmentValues {
  var cookingTimers: CookingTimers? {
    get { self[CookingTimersKey.self] }
    set { self[CookingTimersKey.self] = newValue }
  }
}

/// Timers can be handled from the library even after navigation or a remote Finish.
struct CookingTimerHost: ViewModifier {
  let timers: CookingTimers
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.locale) private var locale
  @State private var showsTimers = false

  func body(content: Content) -> some View {
    content
      .environment(\.cookingTimers, timers)
      .safeAreaInset(edge: .bottom) {
        if !timers.timers.isEmpty || timers.storageFailed {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            let hasElapsed = timers.timers.contains { timer in
              if case .elapsed = timer.status(at: context.date) { return true }
              return false
            }
            Button { showsTimers = true } label: {
              Label(hasElapsed ? LocalizedStringResource.sessionTimerFinishedAlertTitle : .sessionTimerTitle,
                    systemImage: hasElapsed ? "timer.circle.fill" : "timer")
            }
            .accessibilityIdentifier("cooking-timers")
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(.bar)
            .task(id: context.date) {
              guard scenePhase == .active else { return }
              for timer in timers.takeNewlyElapsed(now: context.date) {
                AccessibilityNotification.Announcement(
                  LocalizedStringResource.sessionTimerFinishedAnnouncement(name: timer.name).localized(for: locale)
                ).post()
              }
            }
          }
        }
      }
      .sheet(isPresented: $showsTimers) {
        NavigationStack { CookingTimerPanel(timers: timers, close: { showsTimers = false }) }
          .frame(minWidth: 300, minHeight: 340)
      }
      .task(id: scenePhase) {
        guard scenePhase == .active else { return }
        timers.reloadAfterFailure()
        await timers.refreshAlerts()
      }
  }
}

struct CookingTimerStartButton: View {
  let sessionID: UUID
  var instructionID: UUID?
  let name: String
  var suggestedDuration: Int?
  @Environment(\.cookingTimers) private var timers
  @State private var showsSetup = false

  var body: some View {
    if let timers {
      Button { showsSetup = true } label: {
        Label(.sessionTimerAdd, systemImage: "timer")
      }
      .accessibilityIdentifier(instructionID == nil ? "start-session-timer" : "start-instruction-timer")
      .sheet(isPresented: $showsSetup) {
        NavigationStack {
          CookingTimerSetup(timers: timers, sessionID: sessionID, instructionID: instructionID,
                           name: name, suggestedDuration: suggestedDuration, close: { showsSetup = false })
        }
        .frame(minWidth: 300, minHeight: 320)
      }
    }
  }
}

private struct CookingTimerSetup: View {
  let timers: CookingTimers
  let sessionID: UUID
  let instructionID: UUID?
  let close: () -> Void
  @State private var name: String
  @State private var minutes: Int?
  @State private var seconds: Int?

  init(timers: CookingTimers, sessionID: UUID, instructionID: UUID?, name: String,
       suggestedDuration: Int?, close: @escaping () -> Void) {
    self.timers = timers
    self.sessionID = sessionID
    self.instructionID = instructionID
    self.close = close
    let suggested = max(0, suggestedDuration ?? 0)
    _name = State(initialValue: name)
    _minutes = State(initialValue: suggested / 60)
    _seconds = State(initialValue: suggested % 60)
  }

  var body: some View {
    Form {
      TextField(.sessionTimerName, text: $name)
      TextField(.sessionTimerMinutes, value: $minutes, format: .number.grouping(.never))
      TextField(.sessionTimerSeconds, value: $seconds, format: .number.grouping(.never))
      CookingTimerAlertStatus(timers: timers)
    }
    .formStyle(.grouped)
    .navigationTitle(.sessionTimerAdd)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) { Button(.actionCancel, action: close) }
      ToolbarItem(placement: .confirmationAction) {
        Button(.sessionTimerStart) {
          if let duration, timers.start(name: name, duration: duration, sessionID: sessionID,
                                        instructionID: instructionID) != nil {
            close()
          }
        }
        .disabled(duration == nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
    .task { await timers.refreshAlerts() }
  }

  private var duration: Int? {
    guard let minutes, let seconds,
          (0...Int(Int32.max)).contains(seconds),
          (0...Int(Int32.max / 60)).contains(minutes) else { return nil }
    let total = minutes * 60 + seconds
    return (1...Int(Int32.max)).contains(total) ? total : nil
  }
}

private struct CookingTimerPanel: View {
  let timers: CookingTimers
  let close: () -> Void

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      List {
        CookingTimerAlertStatus(timers: timers)
        ForEach(timers.timers) { timer in
          timerRow(timer, now: context.date)
        }
      }
    }
    .navigationTitle(.sessionTimerTitle)
    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(.actionDone, action: close) } }
  }

  private func timerRow(_ timer: CookingTimer, now: Date) -> some View {
    let status = timer.status(at: now)
    return VStack(alignment: .leading, spacing: 6) {
      Text(timer.name).font(.headline)
      switch status {
      case let .running(remaining):
        Text(Duration.seconds(remaining.rounded(.up)), format: .time(pattern: .hourMinuteSecond))
          .monospacedDigit()
      case let .paused(remaining):
        Text(.sessionTimerPaused)
        Text(Duration.seconds(remaining.rounded(.up)), format: .time(pattern: .hourMinuteSecond))
          .monospacedDigit()
      case let .elapsed(elapsed):
        Text(.sessionTimerElapsed)
        Text(Duration.seconds(elapsed.rounded(.down)), format: .time(pattern: .hourMinuteSecond))
          .monospacedDigit()
      }
      Menu {
        switch status {
        case .running: Button(.sessionTimerPause) { timers.pause(timer.id) }
        case .paused: Button(.sessionTimerResume) { timers.resume(timer.id) }
        case .elapsed: EmptyView()
        }
        Button(.sessionTimerRestart) { timers.restart(timer.id) }
        if case .elapsed = status {
          Button(.sessionTimerDismiss) { timers.cancel(timer.id) }
        } else {
          Button(.sessionTimerCancel, role: .destructive) { timers.cancel(timer.id) }
        }
      } label: {
        Label(timer.name, systemImage: "ellipsis.circle")
          .labelStyle(.iconOnly)
      }
    }
    .accessibilityElement(children: .contain)
  }
}

private struct CookingTimerAlertStatus: View {
  let timers: CookingTimers

  var body: some View {
    if timers.storageFailed {
      Text(.sessionTimerStorageFailed)
      if timers.storageNeedsRecovery {
        Button(.actionTryAgain) {
          timers.reloadAfterFailure()
          Task { await timers.refreshAlerts() }
        }
      }
    }
    if timers.alertFailed {
      Text(.sessionTimerAlertFailed)
      Button(.actionTryAgain) { Task { await timers.refreshAlerts() } }
    }
    switch timers.alertAccess {
    case .needsPermission:
      Text(.sessionTimerAlertExplanation)
      Button(.sessionTimerAllowAlerts) { Task { await timers.requestAlertAccess() } }
    case .denied: Text(.sessionTimerAlertsDenied)
    case .quiet: Text(.sessionTimerAlertsQuiet)
    case .unknown, .available: EmptyView()
    }
  }
}
