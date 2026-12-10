// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreSpotlight
import SwiftUI

/// The native application entry point and owner of scene-level presentation.
///
/// Startup remains visible while ``AppStartupCoordinator`` prepares the
/// application graph. The same prepared dependencies then feed the iOS window,
/// the macOS window, and the macOS Settings scene.
///
/// The system calls SwiftUI's default `App.main()` for this `@main` conformer;
/// SwiftUI evaluates `body` and creates windows from its scene declarations.
/// The app retains one startup
/// coordinator through `@StateObject`; creating another library window therefore
/// shares the prepared models rather than preparing another store. Each window's
/// ``ContentView`` owns its own sheets and split-view columns.
@main
struct KitchenMemoryApp: App {
#if !os(macOS)
  @UIApplicationDelegateAdaptor(OrganizationHistoryApplicationDelegate.self) private var historyLifecycle
#endif
  @Environment(\.scenePhase) private var scenePhase
  @StateObject private var startup: AppStartupCoordinator
  @State private var integrationFailure: RecipeIntegrationFailure?

  init() {
    let coordinator = AppStartupCoordinator()
    RecipeIntegrationRuntime.shared.startup = coordinator
    _startup = StateObject(wrappedValue: coordinator)
  }

  /// Declares the scenes SwiftUI manages, including system-invoked background refresh.
  var body: some Scene {
#if os(macOS)
    WindowGroup(id: RecipeLibraryCommands.windowID) {
      applicationContent.background(RecipeIntegrationWindowRegistration())
    }
    .commands {
      SidebarCommands()
      OrganizationHistoryCommands(storeRefresh: startup.state.preparedApp?.storeRefresh)
      RecipeLibraryCommands(app: startup.state.preparedApp)
      KitchenCommands(model: startup.state.preparedApp?.libraryModel,
                      storeRefresh: startup.state.preparedApp?.storeRefresh)
    }

    Window(Text(.recipeImportTitle), id: RecipeLibraryCommands.importWindowID) {
      if let app = startup.state.preparedApp {
        RecipeImportWindow(model: app.libraryModel)
          .environment(\.storeRefresh, app.storeRefresh)
          .modifier(NativeKitchenOwnerLock(refresh: app.storeRefresh))
      }
    }
    .defaultLaunchBehavior(.suppressed)
    .restorationBehavior(.disabled)
    .commandsRemoved()

    Settings {
      settingsContent
    }
#else
    WindowGroup {
      applicationContent
    }
    .backgroundTask(.appRefresh(BackgroundMaintenance.identifier)) {
      await BackgroundMaintenance.requestOpportunity()
      await startup.performBackgroundMaintenance()
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background {
        Task { await BackgroundMaintenance.requestOpportunity() }
      }
    }
#endif
  }

  @ViewBuilder
  private var applicationContent: some View {
#if TESTING
    if let identifier = UndoQualificationModel.launchIdentifier {
      UndoQualificationView(identifier: identifier)
    } else {
      ordinaryApplicationContent
    }
#else
    ordinaryApplicationContent
#endif
  }

  private var ordinaryApplicationContent: some View {
    ContentView(
      startupState: startup.state,
      retryStartup: retryPreparation
    )
    .background(startupFrameObserver)
    .onContinueUserActivity(CSSearchableItemActionType, perform: openSpotlightResult)
    .alert(.integrationOpenTitle, isPresented: Binding(
      get: { integrationFailure != nil },
      set: { if !$0 { integrationFailure = nil } }
    )) {
      Button(.actionCancel, role: .cancel) { integrationFailure = nil }
    } message: {
      if let failure = integrationFailure { Text(failure.message) }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active, case .unavailable = startup.state {
        AppRuntime.retrySpotlightRetirement()
      }
    }
    // SwiftUI reruns this view task when the shell phase changes. Maintenance
    // still checks its own eligibility; an active scene is only an opportunity.
    .task(id: AppShellPresentation(state: startup.state)) {
      if scenePhase == .active, let app = startup.state.preparedApp {
        app.recordsMaintenance.launchOpportunity()
      }
    }
    .modifier(NativeKitchenOwnerLock(refresh: startup.state.preparedApp?.storeRefresh))
  }

#if os(macOS)
  @ViewBuilder
  private var settingsContent: some View {
    switch startup.state {
    case .preparing:
      KitchenLoadingView()
        .background(startupFrameObserver)
    case .ready(let dependencies):
      NavigationStack {
        KitchenSettingsView(
          model: dependencies.libraryModel,
          cloudSyncSettings: dependencies.cloudSyncSettings,
          safariImportPreferences: dependencies.safariImportPreferences
        )
      }
      .modifier(NativeKitchenOwnerLock(refresh: dependencies.storeRefresh))
    case .unavailable:
      KitchenUnavailableView(retry: retryPreparation)
    }
  }
#endif

  private var startupFrameObserver: some View {
    StartupFrameObserver {
      startup.startupSurfacePresented()
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func openSpotlightResult(_ activity: NSUserActivity) {
    guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
          let reference = RecipeIntegrationReference(identifier: identifier),
          case .recipe = reference else {
      integrationFailure = .invalidReference
      return
    }
    Task {
      do {
        try await RecipeIntegrationRuntime.shared.open(reference)
      } catch let failure as RecipeIntegrationFailure {
        integrationFailure = failure
      } catch is CancellationError {
        return
      } catch {
        integrationFailure = .libraryUnavailable
      }
    }
  }

  private func retryPreparation() {
    startup.retry()
  }
}
