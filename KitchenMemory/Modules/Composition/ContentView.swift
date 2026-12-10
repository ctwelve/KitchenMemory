// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

/// The adaptive application shell for startup, library, and Cooking Session destinations.
///
/// The shell preserves library navigation on regular-width and Mac layouts and
/// uses compact navigation on iPhone. It routes already-derived presentation
/// state; KitchenKit remains responsible for business behavior and durable
/// Session lifecycle.
///
/// SwiftUI owns this view's `@State` storage for each window's view identity;
/// repeated `body` evaluation does not recreate its presentation state. The
/// supplied ``PreparedApp`` models are shared references, so an accepted
/// destination changes across windows while dialogs and column layout stay local.
struct ContentView: View {
  let startupState: AppStartupState
  let retryStartup: () -> Void
  @Environment(\.locale) private var locale
  @SceneStorage("recipeOrganization.logicalSceneID") private var logicalSceneID = UUID().uuidString
  @State private var organizationHistory: OrganizationHistoryPresentation?
  @State private var smartFolderWindow = SmartFolderWindow()
  @State private var photoCaptions = SessionPhotoCaptionDrafts()
  @State private var captionScope: UUID?
  @State private var activeSheet: ActiveRecipeSheet?
  @State private var planningSheet: PlannedCookSheetDestination?
  @State private var columnVisibility = LibraryNavigationPolicy.initialVisibility
  @State private var preferredCompactColumn: NavigationSplitViewColumn = .content
  @State private var temporaryOrganization = false
  @State private var isShowingResetConfirmation = false
  @State private var dismissedDetachedDraftID: CookingSession.ID?
#if !os(macOS)
  @State private var isShowingSettings = false
#endif

  private var libraryWithHistory: some View {
    Group {
      if let dependencies = preparedApp {
        OrganizationHistoryNativeHost(history: organizationHistory, storeRefresh: dependencies.storeRefresh) {
          persistentRecipeLibrary(dependencies)
            .environment(\.organizationHistory, organizationHistory)
            .environment(\.recipeSessionObservations, RecipeSessionObservationEnvironment(
              sessions: dependencies.cookingSessions, library: dependencies.libraryModel
            ))
            .environment(\.plannedCookLinks, .init(service: dependencies.plannedCooks,
              open: { openPlanning(.plan($0)) }))
            .modifier(CookingTimerHost(timers: dependencies.cookingTimers))
        }
      } else {
        phaseContent
      }
    }
    // A view task runs when this shell appears and restarts when its phase
    // changes. Multiple windows may invoke it; the retained models' load guards
    // make initialization idempotent instead of tying data lifetime to a view.
    .task(id: ownerIsAdmitted ? shellPresentation : nil) {
      guard ownerIsAdmitted else { return }
      preparedApp?.libraryModel.loadIfNeeded()
      preparedApp?.sessionModel.loadIfNeeded()
    }
    .task(id: ownerIsAdmitted ? preparedApp?.organizationHistory.generation : nil) {
      guard ownerIsAdmitted, let registry = preparedApp?.organizationHistory,
            let sceneID = UUID(uuidString: logicalSceneID) else { return }
      let presentation = registry.presentation(for: sceneID)
      if captionScope != registry.generation {
        photoCaptions.reset()
        captionScope = registry.generation
      }
      presentation.photoCaptionDrafts = photoCaptions
      organizationHistory = presentation
      presentation.updateLocale(locale)
      await presentation.open()
      presentation.resumeDraftWork()
    }
    .onChange(of: ownerIsAdmitted) { _, _ in organizationHistory?.refreshAvailability() }
    .onChange(of: locale) { _, locale in organizationHistory?.updateLocale(locale) }
    .onChange(of: preparedApp?.libraryModel.drafts.drafts.map(\.id)) { _, _ in
      organizationHistory?.refreshAvailability()
    }
    .onChange(of: preparedApp?.libraryModel.drafts.storageIsAvailable) { _, _ in
      organizationHistory?.refreshAvailability()
    }
    .alert(.historyNeedsAttention, isPresented: Binding(
      get: { organizationHistory?.failed == true },
      set: { organizationHistory?.failed = $0 }
    )) {
      Button(.actionTryAgain) { Task { await organizationHistory?.retry() } }
      if organizationHistory?.canDiscardRejectedCompensation == true {
        Button(.organizationDiscardRejected, role: .destructive) {
          Task { await organizationHistory?.discardRejectedCompensation() }
        }
      }
      Button(.actionCancel, role: .cancel) {}
    } message: { Text(organizationHistory?.failureMessage ?? .organizationUndoUnavailableMessage) }
    .tint(Color("AccentColor"))
  }

  private var libraryWithSessionPrompts: some View {
    libraryWithHistory
    .sheet(item: Binding(
      get: { preparedApp?.sessionModel.componentStart },
      set: { preparedApp?.sessionModel.componentStart = $0 }
    )) { prompt in
      let cancel: (() -> Void)? = prompt.isParked ? { preparedApp?.sessionModel.cancelComponentStart(prompt) } : nil
      CookingSessionComponentScaleSheet(requests: prompt.requests, cancelWaitingStart: cancel) { values in
        preparedApp?.sessionModel.startWithComponentScales(prompt, scales: values)
      }
    }
    .alert(.sessionIssueTitle, isPresented: sessionIssueIsPresented) {
      if preparedApp?.sessionModel.issue?.canRetry == true {
        Button(.actionTryAgain) { preparedApp?.sessionModel.retryCurrentIssue() }
      }
      if case .waitingComponentStart? = preparedApp?.sessionModel.issue {
        Button(.actionCancel, role: .destructive) { preparedApp?.sessionModel.cancelCurrentIssue() }
        Button(.actionNotNow, role: .cancel) { preparedApp?.sessionModel.dismissIssuePresentation() }
      } else {
        if preparedApp?.sessionModel.delivery.canDiscardRetainedHistory == true {
          Button(.organizationDiscardRejected, role: .destructive) {
            preparedApp?.sessionModel.delivery.discardRetainedHistory()
          }
        }
        Button(.actionCancel, role: .cancel) {}
      }
    } message: {
      if let issue = preparedApp?.sessionModel.issue {
        Text(issue.message)
      }
    }
    .confirmationDialog(
      .sessionEntryDetachedTitle,
      isPresented: detachedDraftIsPresented,
      titleVisibility: .visible
    ) {
      Button(.sessionEntryDetachedContinue) {
        preparedApp?.sessionModel.continueDetachedEntryDraft()
      }
      Button(.sessionEntryDetachedCopy) {
        preparedApp?.sessionModel.copyAndDiscardDetachedEntryDraft(using: CookingSessionClipboard.copy)
      }
      Button(.sessionEntryDetachedDiscard, role: .destructive) {
        preparedApp?.sessionModel.discardDetachedEntryDraft()
      }
      Button(.actionCancel, role: .cancel) {}
    } message: {
      Text(.sessionEntryDetachedMessage)
    }
    .onChange(of: preparedApp?.libraryModel.navigation.destination) { _, _ in
      dismissedDetachedDraftID = nil
    }
  }

  var body: some View {
    libraryWithSessionPrompts
    .modifier(RecipeDraftFailureAlert(model: preparedApp?.libraryModel))
    .alert(.organizationFailed, isPresented: Binding(
      get: { preparedApp?.libraryModel.organization?.failed == true },
      set: { preparedApp?.libraryModel.organization?.failed = $0 }
    )) { Button(.actionCancel, role: .cancel) {} } message: { Text(.organizationFailureMessage) }
    .modifier(LibraryMenuBridge(
      actions: libraryActions,
      isAvailable: ownerIsAdmitted && activeSheet == nil && planningSheet == nil && !isShowingResetConfirmation
    ))
    .environment(\.storeRefresh, preparedApp?.storeRefresh)
    .environment(\.sessionPhotoCaptions, photoCaptions)
  }

  private var shellPresentation: AppShellPresentation {
    AppShellPresentation(state: startupState)
  }

  private var preparedApp: PreparedApp? { startupState.preparedApp }
  private var ownerIsAdmitted: Bool { preparedApp?.storeRefresh.nativeOwnerIsAdmitted != false }

  @ViewBuilder
  private var phaseContent: some View {
    switch startupState {
    case .preparing:
      KitchenLoadingView()
    case .unavailable:
      KitchenUnavailableView(retry: retryStartup)
    case .ready(let dependencies):
      preparedContent(dependencies)
    }
  }

  private func preparedContent(_ dependencies: PreparedApp) -> some View {
    persistentRecipeLibrary(dependencies)
  }

  private func persistentRecipeLibrary(_ dependencies: PreparedApp) -> some View {
    AdaptiveLibraryShell(visibility: $columnVisibility, preferredColumn: $preferredCompactColumn,
                         temporarySidebar: $temporaryOrganization) {
      recipeList(dependencies)
#if !os(macOS)
        .toolbar { libraryToolbar }
#endif
    } content: {
      LibraryContentRouter(libraryModel: dependencies.libraryModel, sessionModel: dependencies.sessionModel,
                           smartFolders: dependencies.smartFolders, smartFolderWindow: smartFolderWindow,
                           applyNavigationFocus: applyAcceptedNavigationFocus)
        .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 480)
#if !os(macOS)
        .toolbar { libraryToolbar }
#endif
    } detail: {
      Group {
        if dependencies.libraryModel.editor != nil {
          persistentDetail
        } else {
          NavigationStack { persistentDetail }
        }
      }
#if !os(macOS)
      .toolbar { libraryToolbar }
#endif
    }
#if os(macOS)
    .toolbar { libraryToolbar }
    .focusedSceneValue(\.resetKitchenAction) {
      if ownerIsAdmitted { isShowingResetConfirmation = true }
    }
    .kitchenResetConfirmation(isPresented: $isShowingResetConfirmation,
                             model: dependencies.libraryModel, locale: locale)
#endif
    .onChange(of: dependencies.libraryModel.startupState, initial: true) { _, startup in
      preferredCompactColumn = LibraryNavigationPolicy.initialColumn(
        startup: startup, focus: dependencies.libraryModel.navigation.focus)
    }
    // Other windows observe accepted destination changes here. An explicit
    // repeat action also applies focus through this window's command closure,
    // because an unchanged destination does not trigger this onChange callback.
    .onChange(of: dependencies.libraryModel.navigation.destination) { _, _ in
      applyAcceptedNavigationFocus()
    }
    .sheet(item: $activeSheet) { _ in
      RecipeLibrarySheetContent(model: dependencies.libraryModel, close: { activeSheet = nil })
    }
    .sheet(item: $planningSheet) { planningContent(dependencies, destination: $0) }
#if !os(macOS)
    .sheet(isPresented: $isShowingSettings) {
      kitchenSettings(dependencies)
    }
#endif
  }

#if !os(macOS)
  private func kitchenSettings(_ dependencies: PreparedApp) -> some View {
    NavigationStack {
      KitchenSettingsView(model: dependencies.libraryModel, cloudSyncSettings: dependencies.cloudSyncSettings,
                          safariImportPreferences: dependencies.safariImportPreferences)
    }
  }
#endif

  private func planningContent(_ dependencies: PreparedApp, destination: PlannedCookSheetDestination) -> some View {
    PlannedCookSheet(service: dependencies.plannedCooks, startDelivery: dependencies.plannedStartDelivery,
      destination: destination) { id in
      dependencies.cookingSessionRepository.refreshFromPersistentStore()
      dependencies.sessionModel.reload(preservingNavigation: true)
      let accepted = dependencies.sessionModel.selectSession(id) || dependencies.sessionModel.observeFinishedSession(id)
      if accepted {
        planningSheet = nil
        applyAcceptedNavigationFocus()
      }
      return accepted
    }
  }

  @ViewBuilder
  private var persistentDetail: some View {
    switch startupState {
    case .preparing:
      KitchenLoadingView()
    case .unavailable:
      KitchenUnavailableView(retry: retryStartup)
    case .ready(let dependencies):
      switch dependencies.libraryModel.startupState {
      case .loading:
        KitchenLoadingView()
      case .choosingSamples:
        SampleRecipeDecisionView(
          accept: dependencies.libraryModel.acceptSampleRecipes,
          decline: dependencies.libraryModel.declineSampleRecipes
        )
      case .ready:
        LibraryDetailRouter(libraryModel: dependencies.libraryModel, sessionModel: dependencies.sessionModel,
                            planRecipe: { openPlanning(.recipe($0)) })
      }
    }
  }

}

private extension ContentView {
  @ToolbarContentBuilder
  var libraryToolbar: some ToolbarContent {
    LibraryToolbar(
      showsKitchenActions: preparedApp != nil,
      actions: libraryActions,
      showSettings: showSettings
    )
  }

  var libraryActions: LibraryCommandActions? {
    preparedApp.map {
      LibraryCommandActions(library: $0.libraryModel, sessions: $0.sessionModel, history: organizationHistory,
                            storeRefresh: $0.storeRefresh,
                            openImport: { activeSheet = .importURL }, focusDestination: applyNavigationFocus)
    }
  }

  func recipeList(_ dependencies: PreparedApp) -> some View {
    RecipeLibrarySidebar(
      model: dependencies.libraryModel,
      sessionModel: dependencies.sessionModel,
      showSessionHistory: {
        libraryActions?.perform(.sessions)
      },
      showDeletedItems: {
        libraryActions?.perform(.deletedItems)
      },
      showRecovery: {
        libraryActions?.perform(.recovery)
      },
      showDrafts: {
        libraryActions?.perform(.drafts)
      },
      showPlans: { openPlanning(.plans) },
      showShopping: { openPlanning(.shopping) },
      smartFolders: dependencies.smartFolders,
      smartFolderWindow: smartFolderWindow,
      selectSmartFolder: { folder in
        if dependencies.libraryModel.navigation.browseRecipes(changingFilter: { smartFolderWindow.select(folder) }) {
          applyAcceptedNavigationFocus()
        }
      },
      browse: { change in
        if dependencies.libraryModel.navigation.browseRecipes(changingFilter: {
          smartFolderWindow.leave()
          change()
        }) {
          applyAcceptedNavigationFocus()
        }
      }
    )
  }

  func openPlanning(_ destination: PlannedCookSheetDestination) {
    guard ownerIsAdmitted, activeSheet == nil, preparedApp?.libraryModel.navigation.canLeave() == true else { return }
    planningSheet = destination
  }

  func applyNavigationFocus(_ focus: RecipeLibraryNavigation.Focus) {
    preferredCompactColumn = LibraryNavigationPolicy.column(for: focus)
  }

  func applyAcceptedNavigationFocus() {
    guard let navigation = preparedApp?.libraryModel.navigation else { return }
    applyNavigationFocus(navigation.focus)
  }

  var sessionIssueIsPresented: Binding<Bool> {
    Binding(
      get: {
        guard let model = preparedApp?.sessionModel else { return false }
        // Save recovery remains beside the readable cook. Clipboard errors and
        // failures outside a cooking destination retain the shell alert.
        if model.issue?.isComponentStart == true { return model.isShowingIssue }
        return model.isShowingIssue && (model.currentSession == nil || model.issue == .clipboard)
      },
      set: { isPresented in
        if !isPresented { preparedApp?.sessionModel.dismissIssuePresentation() }
      }
    )
  }

  var detachedDraftIsPresented: Binding<Bool> {
    Binding(
      get: {
        guard let draft = preparedApp?.sessionModel.detachedEntryDraft else { return false }
        return draft.sessionID != dismissedDetachedDraftID
      },
      set: { isPresented in
        if !isPresented {
          dismissedDetachedDraftID = preparedApp?.sessionModel.detachedEntryDraft?.sessionID
        }
      }
    )
  }

  func showSettings() {
#if !os(macOS)
    if ownerIsAdmitted { isShowingSettings = true }
#endif
  }
}
