// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import CoreData

enum AppLaunchPlanError: Error, Equatable {
  case cloudKitContainerIdentifierMissing
  case simulatedStartupFailure
  case cloudOwnerRequiresVerification
}

struct AppLaunchInputs {
  static let cloudKitContainerInfoKey = "KitchenMemoryCloudKitContainerIdentifier"

  var arguments: [String]
  var environment: [String: String]
  var infoDictionary: [String: Any]
  var buildEnvironment: AppBuildEnvironment

  // Hosted XCTest supplies this path even when a platform plan omits --unit-testing.
  var usesHostedUnitTests: Bool { environment["XCTestConfigurationFilePath"] != nil }

  var usesInMemoryStore: Bool {
    buildEnvironment.permitsUITestHarness
      && (arguments.contains("--ui-testing") || arguments.contains("--unit-testing") || usesHostedUnitTests)
  }

  static var current: Self {
    AppLaunchInputs(
      arguments: ProcessInfo.processInfo.arguments,
      environment: ProcessInfo.processInfo.environment,
      infoDictionary: Bundle.main.infoDictionary ?? [:],
      buildEnvironment: .current
    )
  }
}

/// Resolved launch policy shared by every dependency in a prepared graph.
///
/// Resolution happens before opening a store, so tests, local launches, and
/// personal-cloud launches cannot accidentally select inconsistent adapters.
struct AppLaunchPlan: Equatable {
  enum Store: Equatable {
    case inMemory
    case local
    case personalCloud(containerIdentifier: String)

    var isInMemory: Bool {
      self == .inMemory
    }

    var personalCloudContainerIdentifier: String? {
      guard case .personalCloud(let containerIdentifier) = self else { return nil }
      return containerIdentifier
    }

    var synchronization: KitchenMemoryStoreSynchronization {
      guard let personalCloudContainerIdentifier else { return .localOnly }
      return .personalCloud(containerIdentifier: personalCloudContainerIdentifier)
    }
  }

  enum SampleFixture: Equatable {
    case empty
    case installed
  }

  var store: Store
  var sampleFixture: SampleFixture
  var cloudSyncIsEnabledAtLaunch: Bool
  var offersCloudSyncSetting: Bool
  var initializesCloudKitSchema: Bool
  var simulatesStartupFailure: Bool
  var simulatesStartupDelay: Bool

  static func resolve(
    inputs: AppLaunchInputs,
    durableCloudSyncIsEnabled: Bool
  ) throws -> Self {
    let usesTestHarness = inputs.buildEnvironment.permitsUITestHarness
    let usesInMemoryStore = inputs.usesInMemoryStore
    let disablesCloudForUITest = usesTestHarness
      && inputs.arguments.contains("--ui-testing")
      && inputs.arguments.contains("--ui-testing-cloud-sync-disabled")
    let cloudSyncIsEnabled = disablesCloudForUITest ? false : durableCloudSyncIsEnabled
    let synchronizesWithPersonalCloud = cloudSyncIsEnabled
      && inputs.buildEnvironment.synchronizesWithPersonalCloud
      && !inputs.usesHostedUnitTests
    let store: Store
    if usesInMemoryStore {
      store = .inMemory
    } else if synchronizesWithPersonalCloud {
      guard let identifier = inputs.infoDictionary[AppLaunchInputs.cloudKitContainerInfoKey]
        as? String,
        identifier.hasPrefix("iCloud."),
        identifier.count > "iCloud.".count else {
        throw AppLaunchPlanError.cloudKitContainerIdentifierMissing
      }
      store = .personalCloud(containerIdentifier: identifier)
    } else {
      store = .local
    }

    let initializesCloudKitSchema: Bool
#if os(macOS)
    initializesCloudKitSchema = inputs.buildEnvironment.permitsCloudKitSchemaAdministration
      && inputs.arguments.contains("--initialize-cloudkit-schema")
#else
    initializesCloudKitSchema = false
#endif

    return AppLaunchPlan(
      store: store,
      sampleFixture: usesInMemoryStore ? .installed : .empty,
      cloudSyncIsEnabledAtLaunch: cloudSyncIsEnabled,
      offersCloudSyncSetting: inputs.buildEnvironment.offersCloudSyncSetting,
      initializesCloudKitSchema: initializesCloudKitSchema,
      simulatesStartupFailure: usesTestHarness
        && inputs.arguments.contains("--simulate-startup-failure"),
      simulatesStartupDelay: usesTestHarness
        && inputs.arguments.contains("--simulate-startup-delay")
    )
  }
}

/// Builds the application dependency graph from launch policy and platform state.
///
/// This is the composition root: it selects the store, establishes the personal
/// Kitchen, and connects KitchenKit services to application-owned presentation
/// models. UI code should consume ``PreparedApp`` instead of assembling partial
/// graphs of its own.
@MainActor
enum AppRuntime {
  private static let applicationSpotlight = CoreSpotlightRecipeIndex.makeIfAvailable()
    .map { RecipeSpotlight(index: $0) }

  struct TestingConfiguration {
    var library: AppLaunchPlan.SampleFixture = .installed
    var locale: Locale = .current
    var preferencesStore: (any KitchenPreferencesStoring)?
    var sampleProvider: (any SampleRecipeProviding)?
    var initialKitchenWasCreatedOverride: Bool?
    var sessionPresentationStore: (any CookingSessionPresentationStoring)?
    var cookingTimerStore: (any CookingTimerStoring)?
    var plannedStartStore: (any PlannedCookStartStoring)?
    var recipeSpotlightIndex: (any RecipeSpotlightIndexing)?
    var kitchenOwner: KitchenOwnerIdentity?
  }

  /// Prepares the live graph when ``AppStartupCoordinator`` starts an attempt.
  ///
  /// Preferences select transport before a container exists; owner resolution
  /// then precedes Kitchen bootstrap and feature-model construction. Failures
  /// become privacy-safe startup state through ``AppStartupState/prepare(using:)``.
  static func prepare() async -> AppStartupState {
    let inputs = AppLaunchInputs.current
    return await prepare(inputs: inputs, recipeSpotlight: inputs.usesInMemoryStore ? nil : applicationSpotlight)
  }

  static func prepare(inputs: AppLaunchInputs, recipeSpotlight: RecipeSpotlight?) async -> AppStartupState {
    recipeSpotlight?.beginPreparation()
    return await AppStartupState.prepare {
      let durablePreferences = DefaultsKitchenPreferencesStore(
        permitsPersonalPreferencesICloud:
          inputs.buildEnvironment.synchronizesWithPersonalCloud
      )
      let plan = try AppLaunchPlan.resolve(
        inputs: inputs,
        durableCloudSyncIsEnabled:
          durablePreferences.personalCloudSynchronizationEnabled
      )
      if plan.simulatesStartupDelay {
        try await Task.sleep(for: .seconds(8))
      }
      guard !plan.simulatesStartupFailure else {
        throw AppLaunchPlanError.simulatedStartupFailure
      }
      let preferences: any KitchenPreferencesStoring = plan.store.isInMemory
        ? VolatileKitchenPreferencesStore(
          sampleRecipeOnboardingResponse: .accepted,
          personalCloudSynchronizationEnabled: plan.cloudSyncIsEnabledAtLaunch
        )
        : durablePreferences
      try initializeCloudKitSchemaIfRequested(plan: plan)
      let owner = try await KitchenOwnerIdentity.resolve(plan: plan, inputs: inputs)
      try Task.checkCancellation()
      guard owner.cloudAuthority?.verificationAtLaunch != .rejected else {
        throw AppLaunchPlanError.cloudOwnerRequiresVerification
      }
      let app: PreparedApp
      do {
        app = try PreparedApp(
          plan: plan,
          ownerID: owner.id,
          preferences: preferences,
          samples: BundledSampleRecipeProvider(),
          recipeSpotlight: recipeSpotlight,
          cloudAuthority: owner.cloudAuthority
        )
      } catch let error as KitchenMemoryPersistenceError {
        if case .kitchenOwnedByAnotherOwner = error { owner.cloudAuthority?.reject() }
        throw error
      }
#if TESTING
      if plan.store.isInMemory, inputs.arguments.contains("--ui-testing"),
         inputs.arguments.contains("--ui-testing-recovery-fixture") {
        try app.installRecoveryNavigationFixture()
      }
#endif
      return app
    }
  }

  /// When the library remains unavailable, activation can retry a rejected clear.
  static func retrySpotlightRetirement() {
    guard !AppLaunchInputs.current.usesInMemoryStore else { return }
    applicationSpotlight?.beginPreparation()
  }

  /// Builds a disposable graph for previews and tests with injectable local stores.
  ///
  /// This uses the same composition path as a live launch, with an in-memory
  /// container and a stable test owner instead of account lookup.
  static func testing(
    _ configuration: TestingConfiguration = TestingConfiguration()
  ) throws -> PreparedApp {
    let preferences = configuration.preferencesStore
      ?? VolatileKitchenPreferencesStore(sampleRecipeOnboardingResponse: .accepted)
    let plan = AppLaunchPlan(
      store: .inMemory,
      sampleFixture: configuration.library,
      cloudSyncIsEnabledAtLaunch: preferences.personalCloudSynchronizationEnabled,
      offersCloudSyncSetting: false,
      initializesCloudKitSchema: false,
      simulatesStartupFailure: false,
      simulatesStartupDelay: false
    )
    return try PreparedApp(
      plan: plan,
      ownerID: configuration.kitchenOwner?.id ?? KitchenOwner.ID(rawValue: "testing:personal-kitchen-owner"),
      preferences: preferences,
      samples: configuration.sampleProvider ?? BundledSampleRecipeProvider(),
      locale: configuration.locale,
      initialKitchenWasCreatedOverride:
        configuration.initialKitchenWasCreatedOverride,
      sessionPresentationStore: configuration.sessionPresentationStore
        ?? VolatileCookingSessionPresentationStore(),
      cookingTimerStore: configuration.cookingTimerStore,
      plannedStartStore: configuration.plannedStartStore,
      recipeSpotlight: configuration.recipeSpotlightIndex.map { RecipeSpotlight(index: $0) },
      cloudAuthority: configuration.kitchenOwner?.cloudAuthority
    )
  }

  private static func initializeCloudKitSchemaIfRequested(
    plan: AppLaunchPlan
  ) throws {
#if DEVELOP && os(macOS)
    guard plan.initializesCloudKitSchema else { return }
    guard let containerIdentifier = plan.store.personalCloudContainerIdentifier else {
      throw AppLaunchPlanError.cloudKitContainerIdentifierMissing
    }
    try CloudKitDevelopmentSchemaInitializer.initialize(
      containerIdentifier: containerIdentifier
    )
#endif
  }
}

/// The store and KitchenKit services constructed before store/cloud observers attach.
///
/// ``PreparedApp`` adds Session presentation and retains the finished graph.
/// This intermediate value keeps bootstrap order in one place rather than
/// letting each feature create its own container or Kitchen identity.
@MainActor
struct PreparedCore {
  let kitchenID: Kitchen.ID
  let organizationHistory: OrganizationHistoryRegistry
  let modelContainer: NSPersistentContainer
  let libraryModel: RecipeLibraryModel
  let cookingSessionRepository: CoreDataCookingSessionRepository
  let cookingSessions: CookingSessions
  let plannedCooks: PlannedCooks
  let smartFolders: SmartFolderCatalog
  let recipeRepository: CoreDataRecipeRepository
  let ownerID: KitchenOwner.ID
  let locale: Locale

  init(
    plan: AppLaunchPlan,
    ownerID: KitchenOwner.ID,
    preferences: any KitchenPreferencesStoring,
    samples: any SampleRecipeProviding,
    locale: Locale = .current,
    initialKitchenWasCreatedOverride: Bool?
  ) throws {
    modelContainer = try KitchenMemorySchema.makeContainer(
      inMemory: plan.store.isInMemory,
      synchronization: plan.store.synchronization
    )
    recipeRepository = CoreDataRecipeRepository(modelContainer: modelContainer)
    self.ownerID = ownerID
    self.locale = locale
    let preparedKitchen = try KitchenBootstrapService(repository: recipeRepository)
      .prepareInitialKitchenWithStatus(
        named: LocalizedStringResource.kitchenDefaultName.localized(for: locale), ownerID: ownerID)
    kitchenID = preparedKitchen.kitchen.id
    let library = RecipeLibrary(
      kitchenID: preparedKitchen.kitchen.id,
      repository: recipeRepository,
      samples: samples,
      importer: RecipeImportService(),
      resetRepository: CoreDataKitchenResetRepository(modelContainer: modelContainer),
      organizationRepository: CoreDataRecipeOrganizationRepository(modelContainer: modelContainer),
      samplePackRepository: CoreDataSamplePackRepository(modelContainer: modelContainer),
      sampleFolderName: LocalizedStringResource.settingsSamplesFolderName.localized(for: locale),
      sampleTagName: LocalizedStringResource.settingsSamplesTagName.localized(for: locale)
    )
    // Seed the minimal shell fixture without simulating a user's explicit pack request.
    // Pack behavior is exercised by hosted tests starting from an empty Kitchen.
    if plan.sampleFixture == .installed {
      try SampleRecipeInstallService(repository: recipeRepository, samples: samples).install(in: kitchenID)
    }
    let organization = try PreparedOrganization(plan: plan, ownerID: ownerID, preferences: preferences,
      kitchenID: kitchenID, container: modelContainer)
    libraryModel = RecipeLibraryModel(
      library: library, ownerID: ownerID,
      samplePreferences: preferences,
      kitchenWasCreated: initialKitchenWasCreatedOverride ?? preparedKitchen.wasCreated,
      editingStore: plan.store.isInMemory
        ? VolatileRecipeEditingStore()
        : try FileRecipeEditingStore.deviceLocal(ownerID: ownerID),
      organization: organization.model
    )
    organizationHistory = organization.history
    organizationHistory.libraryModel = libraryModel
    libraryModel.installPrepareForResetHandler { [organizationHistory] in try organizationHistory.prepareForReset() }
    cookingSessionRepository = CoreDataCookingSessionRepository(modelContainer: modelContainer)
    (plannedCooks, smartFolders) = preparePlanningAndSearch(kitchenID, recipes: recipeRepository, in: modelContainer)
    organizationHistory.plannedCooks = plannedCooks
    organizationHistory.smartFolders = smartFolders
    cookingSessions = CookingSessions(
      kitchenID: preparedKitchen.kitchen.id,
      recipeRepository: recipeRepository,
      sessionRepository: cookingSessionRepository
    )
  }
}

@MainActor
private func preparePlanningAndSearch(
  _ kitchenID: Kitchen.ID, recipes: CoreDataRecipeRepository, in container: NSPersistentContainer
) -> (PlannedCooks, SmartFolderCatalog) {
  let plans = PlannedCooks(kitchenID: kitchenID, recipeRepository: recipes,
    repository: CoreDataPlannedCookRepository(modelContainer: container))
  let searches = SmartFolderCatalog(service: SmartFolders(kitchenID: kitchenID,
    repository: CoreDataSmartFolderRepository(modelContainer: container)))
  return (plans, searches)
}
