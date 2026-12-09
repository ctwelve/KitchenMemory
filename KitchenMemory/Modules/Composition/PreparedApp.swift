// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftData

/// The complete dependency graph consumed by the prepared application shell.
///
/// It retains the model container and adapters for their required lifetimes and
/// exposes the recipe-library and Cooking Session presentation models used by
/// feature views. External-store notifications re-enter the graph here so both
/// projections refresh from one ownership-reconciled boundary.
///
/// ``AppStartupState/ready(_:)`` holds this value after preparation. Its reference
/// properties keep the same repositories, observable models, and notification
/// observers alive while SwiftUI recreates view values. Retaining the observer
/// properties is functional: releasing an observer stops its notification bridge.
@MainActor
struct PreparedApp {
  let organizationHistory: OrganizationHistoryRegistry
  let modelContainer: ModelContainer
  let libraryModel: RecipeLibraryModel
  let cookingSessionRepository: SwiftDataCookingSessionRepository
  let cookingSessions: CookingSessions
  let cookingTimers: CookingTimers
  let plannedCooks: PlannedCooks
  let smartFolders: SmartFolderCatalog
  let recipeRepository: SwiftDataRecipeRepository
  let ownerID: KitchenOwner.ID
  let locale: Locale
  let sessionModel: CookingSessionPresentationModel
  let persistentStoreChangeObserver: PersistentStoreChangeObserver?
  let personalCloudStatusMonitor: PersonalCloudStatusMonitor?
  let cloudSyncSettings: CloudSyncSettings?
  let recordsMaintenance: AppRecordsMaintenance
  let recipeIntegrations: RecipeIntegrationActions
  let recipeSpotlight: RecipeSpotlight?
  let safariImportPreferences: any SafariImportDestinationStoring

  init(
    plan: AppLaunchPlan,
    ownerID: KitchenOwner.ID,
    preferences: any KitchenPreferencesStoring,
    samples: any SampleRecipeProviding,
    locale: Locale = .current,
    initialKitchenWasCreatedOverride: Bool? = nil,
    sessionPresentationStore: any CookingSessionPresentationStoring
  ) throws {
    let core = try PreparedCore(
      plan: plan,
      ownerID: ownerID,
      preferences: preferences,
      samples: samples,
      locale: locale,
      initialKitchenWasCreatedOverride: initialKitchenWasCreatedOverride
    )
    let (sessionModel, timers) = prepareCookingPresentation(
      core: core, store: sessionPresentationStore, inMemory: plan.store.isInMemory
    )
    organizationHistory = core.organizationHistory
    modelContainer = core.modelContainer
    libraryModel = core.libraryModel
    safariImportPreferences = preferences
    recipeIntegrations = RecipeIntegrationActions(
      model: core.libraryModel, safariPreferences: preferences, locale: locale)
    cookingSessionRepository = core.cookingSessionRepository
    cookingSessions = core.cookingSessions
    cookingTimers = timers
    plannedCooks = core.plannedCooks
    smartFolders = core.smartFolders
    recipeRepository = core.recipeRepository
    self.ownerID = core.ownerID
    self.locale = core.locale
    self.sessionModel = sessionModel
    cloudSyncSettings = plan.offersCloudSyncSetting
      ? CloudSyncSettings(
        preference: preferences,
        isEnabledAtLaunch: plan.cloudSyncIsEnabledAtLaunch
      )
      : nil
    let recordsMaintenance = makeRecordsMaintenance(plan: plan, core: core, sessionModel: sessionModel)
    self.recordsMaintenance = recordsMaintenance
    persistentStoreChangeObserver = makePersistentStoreChangeObserver(
      plan: plan,
      core: core,
      sessionModel: sessionModel,
      afterRefresh: { recordsMaintenance.opportunity() }
    )
    let personalCloudStatusMonitor = makePersonalCloudStatusMonitor(
      plan: plan, core: core, recordsMaintenance: recordsMaintenance
    )
    self.personalCloudStatusMonitor = personalCloudStatusMonitor
    personalCloudStatusMonitor?.start()
    recipeSpotlight = RecipeSpotlight.attach(to: core.libraryModel, inMemory: plan.store.isInMemory)
  }

  /// Reconciles Kitchen ownership before refreshing both feature projections.
  ///
  /// This is an explicit refresh entry point for callers that already know the
  /// store changed; the retained notification observer uses the same helpers.
  /// Failed ownership reconciliation leaves the current presentation intact.
  func reloadAfterExternalStoreChange() {
    guard (try? reconcileKitchenOwnership(repository: recipeRepository, ownerID: ownerID, locale: locale)) != nil else {
      return
    }
    performExternalStoreRefresh(
      libraryModel: libraryModel,
      sessionRepository: cookingSessionRepository,
      sessionModel: sessionModel
    )
    smartFolders.refresh()
    organizationHistory.requestReconciliation()
  }

  static var preview: PreparedApp {
    do {
      return try AppRuntime.testing()
    } catch {
      fatalError("Could not prepare the Kitchen Memory preview: \(error)")
    }
  }
}

@MainActor
private func prepareCookingPresentation(
  core: PreparedCore, store: any CookingSessionPresentationStoring, inMemory: Bool
) -> (CookingSessionPresentationModel, CookingTimers) {
  let model = CookingSessionPresentationModel(
    sessions: core.cookingSessions, store: store, navigation: core.libraryModel.navigation,
    photoStore: makeSessionPhotoStagingStore(kitchenID: core.kitchenID, inMemory: inMemory)
  )
  let repository = core.cookingSessionRepository
  core.organizationHistory.installSessions(model, repository: repository)
  let timers = CookingTimers.applicationStore(inMemory: inMemory)
  let smartFolders = core.smartFolders
  core.libraryModel.installResetPresentationHandler {
    repository.refreshFromPersistentStore()
    model.resetAfterKitchenReset()
    timers.clear()
    smartFolders.refresh()
  }
  return (model, timers)
}

@MainActor
private func makeSessionPhotoStagingStore(kitchenID: Kitchen.ID, inMemory: Bool) -> SessionPhotoStagingStore? {
  let root: URL?
  if inMemory {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
  } else {
    root = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true)
  }
  guard let root else { return nil }
  let folder = root.appendingPathComponent("CookingSessionPhotoStaging", isDirectory: true)
    .appendingPathComponent(kitchenID.rawValue.uuidString, isDirectory: true)
  return SessionPhotoStagingStore(directory: folder)
}

@MainActor
private func makePersonalCloudStatusMonitor(
  plan: AppLaunchPlan,
  core: PreparedCore,
  recordsMaintenance: AppRecordsMaintenance
) -> PersonalCloudStatusMonitor? {
  return plan.store.personalCloudContainerIdentifier.map { containerIdentifier in
    PersonalCloudStatusMonitor(
      accountChecker: CloudKitAccountChecker(
        containerIdentifier: containerIdentifier
      ),
      relevantStoreIdentifiers: recordsMaintenance.storeIdentifiers,
      onSuccessfulTransfer: { recordsMaintenance.observedSuccessfulTransfer(at: $0) },
      onStatusChange: { core.libraryModel.updatePersonalCloudStatus($0) }
    )
  }
}
