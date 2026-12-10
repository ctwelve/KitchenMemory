// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import CoreData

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
  let modelContainer: NSPersistentContainer
  let libraryModel: RecipeLibraryModel
  let cookingSessionRepository: CoreDataCookingSessionRepository
  let cookingSessions: CookingSessions
  let cookingTimers: CookingTimers
  let plannedCooks: PlannedCooks
  let plannedStartDelivery: PlannedCookStartDelivery
  let smartFolders: SmartFolderCatalog
  let recipeRepository: CoreDataRecipeRepository
  let ownerID: KitchenOwner.ID
  let locale: Locale
  let sessionModel: CookingSessionPresentationModel
  let storeRefresh: AppStoreRefresh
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
    sessionPresentationStore: (any CookingSessionPresentationStoring)? = nil,
    cookingTimerStore: (any CookingTimerStoring)? = nil,
    plannedStartStore: (any PlannedCookStartStoring)? = nil,
    recipeSpotlight: RecipeSpotlight? = nil,
    cloudAuthority: KitchenOwnerIdentity.CloudAuthority? = nil
  ) throws {
    let core = try PreparedCore(
      plan: plan,
      ownerID: ownerID,
      preferences: preferences,
      samples: samples,
      locale: locale,
      initialKitchenWasCreatedOverride: initialKitchenWasCreatedOverride
    )
    let cooking = try prepareCookingPresentation(
      core: core, plan: plan, store: sessionPresentationStore,
      timerStore: cookingTimerStore, plannedStartStore: plannedStartStore
    )
    let sessionModel = cooking.model
    organizationHistory = core.organizationHistory
    modelContainer = core.modelContainer
    libraryModel = core.libraryModel
    safariImportPreferences = preferences
    cookingSessionRepository = core.cookingSessionRepository
    cookingSessions = core.cookingSessions
    cookingTimers = cooking.timers
    plannedCooks = core.plannedCooks
    self.plannedStartDelivery = cooking.plannedStarts
    smartFolders = core.smartFolders
    recipeRepository = core.recipeRepository
    self.ownerID = core.ownerID
    self.locale = core.locale
    self.sessionModel = sessionModel
    self.recipeSpotlight = recipeSpotlight
    let storeRefresh = AppStoreRefresh(core: core, sessionModel: sessionModel,
      recipeSpotlight: recipeSpotlight, cloudAuthority: cloudAuthority,
      observesApplicationActivation: !plan.store.isInMemory)
    self.storeRefresh = storeRefresh
    core.libraryModel.authoringOwnerEpoch = { [weak storeRefresh] in storeRefresh?.validatedOwnerEpoch }
    core.libraryModel.exportOwnerMatches = {
      [repository = core.recipeRepository, kitchenID = core.kitchenID, owner = core.ownerID] in
      try repository.kitchen(id: kitchenID)?.ownerID == owner
    }
    cookingTimers.announcementIsAllowed = { [weak storeRefresh] in storeRefresh?.nativeOwnerIsAdmitted == true }
    core.organizationHistory.storeRefresh = storeRefresh
    recipeIntegrations = RecipeIntegrationActions(
      model: core.libraryModel, safariPreferences: preferences, locale: locale,
      ownerEpoch: { [weak storeRefresh] in storeRefresh?.validatedOwnerEpoch })
    cloudSyncSettings = plan.offersCloudSyncSetting
      ? CloudSyncSettings(
        preference: preferences,
        isEnabledAtLaunch: plan.cloudSyncIsEnabledAtLaunch
      )
      : nil
    let recordsMaintenance = makeRecordsMaintenance(plan: plan, core: core, storeRefresh: storeRefresh)
    self.recordsMaintenance = recordsMaintenance
    persistentStoreChangeObserver = makePersistentStoreChangeObserver(
      plan: plan,
      refresh: storeRefresh,
      afterRefresh: { recordsMaintenance.opportunity() }
    )
    let personalCloudStatusMonitor = makePersonalCloudStatusMonitor(
      plan: plan, core: core, recordsMaintenance: recordsMaintenance
    )
    self.personalCloudStatusMonitor = personalCloudStatusMonitor
    personalCloudStatusMonitor?.start()
  }

  /// Reconciles Kitchen ownership before refreshing both feature projections.
  ///
  /// This is an explicit refresh entry point for callers that already know the
  /// store changed; the retained notification observer uses the same helpers.
  /// Failed ownership reconciliation leaves the current presentation intact.
  func reloadAfterExternalStoreChange() {
    storeRefresh.perform()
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
private struct PreparedCookingPresentation {
  let model: CookingSessionPresentationModel
  let timers: CookingTimers
  let plannedStarts: PlannedCookStartDelivery
}

@MainActor
private func prepareCookingPresentation(
  core: PreparedCore, plan: AppLaunchPlan, store: (any CookingSessionPresentationStoring)?,
  timerStore: (any CookingTimerStoring)?, plannedStartStore: (any PlannedCookStartStoring)?
) throws -> PreparedCookingPresentation {
  let localWorkRoot = plan.store.isInMemory
    ? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    : URL.applicationSupportDirectory
  let storeID = try LocalCookingWorkScope.storeIdentity(
    for: core.modelContainer, inMemory: plan.store.isInMemory)
  let scope = LocalCookingWorkScope(
    ownerID: core.ownerID, storeID: storeID, kitchenID: core.kitchenID, baseURL: localWorkRoot)
  let plannedStarts = PlannedCookStartDelivery(service: core.plannedCooks,
    store: plannedStartStore ?? (plan.store.isInMemory
      ? VolatilePlannedCookStartStore()
      : FilePlannedCookStartStore(url: scope.plannedStartFile)))
  let model = CookingSessionPresentationModel(
    sessions: core.cookingSessions, store: store ?? (plan.store.isInMemory
      ? VolatileCookingSessionPresentationStore()
      : DefaultsCookingSessionPresentationStore(namespace: scope.defaultsNamespace)),
    navigation: core.libraryModel.navigation,
    photoStore: SessionPhotoStagingStore(directory: scope.photoDirectory)
  )
  let repository = core.cookingSessionRepository
  core.organizationHistory.installSessions(model, repository: repository)
  let timers = timerStore.map { CookingTimers(store: $0, alerts: InertCookingTimerAlerts()) }
    ?? CookingTimers.applicationStore(inMemory: plan.store.isInMemory, scope: scope)
  core.libraryModel.installPrepareForResetHandler {
    try core.organizationHistory.prepareForReset()
    try timers.resetForKitchenReset()
    try model.delivery.prepareForKitchenReset()
    try plannedStarts.reset()
  }
  let smartFolders = core.smartFolders
  core.libraryModel.installResetPresentationHandler {
    repository.refreshFromPersistentStore()
    model.resetAfterKitchenReset()
    smartFolders.refresh()
  }
  return PreparedCookingPresentation(model: model, timers: timers, plannedStarts: plannedStarts)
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
