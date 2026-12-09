// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Combine
import Foundation

/// The privacy-safe result of preparing the application dependency graph.
///
/// Underlying framework errors are deliberately collapsed to ``unavailable``
/// because persistence failures may contain local paths or account-related
/// identifiers that must not become presentation or diagnostic state.
enum AppStartupState {
  case preparing
  case ready(PreparedApp)
  case unavailable

  static func prepare(using makePreparedApp: () async throws -> PreparedApp) async -> Self {
    do {
      return .ready(try await makePreparedApp())
    } catch {
      // Persistence and CloudKit errors can contain local paths or framework
      // identifiers. Do not read, interpolate, or retain the underlying error.
      return .unavailable
    }
  }

  var preparedApp: PreparedApp? {
    guard case .ready(let preparedApp) = self else { return nil }
    return preparedApp
  }
}

enum AppShellPresentation: Hashable {
  case loading
  case recovery
  case ready

  init(state: AppStartupState) {
    switch state {
    case .preparing:
      self = .loading
    case .ready:
      self = .ready
    case .unavailable:
      self = .recovery
    }
  }
}

enum AppStartupMilestone: Equatable {
  case startupSurfacePresented
  case preparationStarted
  case preparationRetired
  case preparationReady
  case preparationUnavailable
}

struct AppStartupTimingMarker: Equatable {
  let milestone: AppStartupMilestone
  let elapsed: TimeInterval
}

@MainActor
final class AppStartupDiagnostics {
  static let maximumMilestones = 16
  static let live = AppStartupDiagnostics()

  private let maximumMilestones: Int
  private let uptime: @MainActor () -> TimeInterval
  private let launchUptime: TimeInterval
  private(set) var markers: [AppStartupTimingMarker] = []

  init(
    maximumMilestones: Int = AppStartupDiagnostics.maximumMilestones,
    uptime: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
  ) {
    self.maximumMilestones = max(0, maximumMilestones)
    self.uptime = uptime
    launchUptime = uptime()
  }

  static func recordLive(_ milestone: AppStartupMilestone) {
    live.record(milestone)
  }

  func record(_ milestone: AppStartupMilestone) {
#if DEBUG
    guard markers.count < maximumMilestones else { return }
    markers.append(
      AppStartupTimingMarker(
        milestone: milestone,
        elapsed: uptime() - launchUptime
      )
    )
#endif
  }
}

/// Coordinates one cancellable application-preparation attempt at a time.
///
/// Preparation begins after the startup surface is presented so first-frame
/// timing stays observable. A retry retires any in-flight result before starting
/// a fresh attempt, preventing stale dependencies from reaching the UI.
@MainActor
final class AppStartupCoordinator: ObservableObject {
  @Published private(set) var state: AppStartupState = .preparing

  private let prepareApplication: @MainActor () async -> AppStartupState
  private let recordMilestone: @MainActor (AppStartupMilestone) -> Void
  private var preparationTask: Task<Void, Never>?
  private var retryIsPending = false
  private var startupSurfaceHasPresented = false

  init(
    prepareApplication: @escaping @MainActor () async -> AppStartupState = AppRuntime.prepare,
    recordMilestone: @escaping @MainActor (AppStartupMilestone) -> Void =
      AppStartupDiagnostics.recordLive
  ) {
    self.prepareApplication = prepareApplication
    self.recordMilestone = recordMilestone
  }

  /// Starts foreground preparation after ``StartupFrameObserver`` reports a frame.
  ///
  /// More than one scene can report its startup surface. The coordinator accepts
  /// the first report only, keeping graph preparation app-owned rather than
  /// starting another attempt for every window.
  func startupSurfacePresented() {
    guard !startupSurfaceHasPresented else { return }
    startupSurfaceHasPresented = true
    recordMilestone(.startupSurfacePresented)
    prepareIfNeeded()
  }

  /// Resolves the existing graph for an authenticated integration, including a cold
  /// background launch. It does not retry an already failed initialization silently.
  func prepareForIntegration() async -> PreparedApp? {
    if case .preparing = state { prepareIfNeeded() }
    while let preparationTask, !Task.isCancelled {
      await preparationTask.value
    }
    return Task.isCancelled ? nil : state.preparedApp
  }

  /// A system-granted background launch need not present a window to prepare the same graph.
  func performBackgroundMaintenance() async {
    guard !Task.isCancelled else { return }
    if state.preparedApp == nil { prepareIfNeeded() }
    let preparation = preparationTask
    let ownsPreparation = !startupSurfaceHasPresented
    await withTaskCancellationHandler {
      await preparation?.value
    } onCancel: {
      if ownsPreparation { preparation?.cancel() }
    }
    guard !Task.isCancelled else { return }
    await state.preparedApp?.recordsMaintenance.performOpportunity()
  }

  /// Requests a new attempt after retiring any in-flight preparation result.
  ///
  /// Cancellation is cooperative: the old operation can still return a graph.
  /// `retryIsPending` prevents publishing that result and starts the replacement
  /// only after the old attempt has returned.
  func retry() {
    state = .preparing
    guard let preparationTask else {
      prepareIfNeeded()
      return
    }
    retryIsPending = true
    preparationTask.cancel()
  }

  private func prepareIfNeeded() {
    guard preparationTask == nil, state.preparedApp == nil else { return }
    recordMilestone(.preparationStarted)
    // This task belongs to the coordinator, unlike ContentView's appearance
    // task. Window recomposition therefore cannot restart store preparation.
    preparationTask = Task { [weak self] in
      guard let self else { return }
      let preparedState = await prepareApplication()
      if retryIsPending {
        recordMilestone(.preparationRetired)
        retryIsPending = false
        preparationTask = nil
        prepareIfNeeded()
        return
      }
      guard !Task.isCancelled else {
        preparationTask = nil
        if startupSurfaceHasPresented { prepareIfNeeded() }
        return
      }
      state = preparedState
      preparationTask = nil
      switch preparedState {
      case .preparing:
        break
      case .ready:
        recordMilestone(.preparationReady)
      case .unavailable:
        recordMilestone(.preparationUnavailable)
      }
    }
  }
}
