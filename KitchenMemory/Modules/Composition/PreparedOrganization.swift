// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import CoreData

@MainActor
struct PreparedOrganization {
  let model: RecipeOrganizationModel
  let history: OrganizationHistoryRegistry

  init(plan: AppLaunchPlan, ownerID: KitchenOwner.ID, preferences: any KitchenPreferencesStoring,
       kitchenID: Kitchen.ID, container: NSPersistentContainer) throws {
    let storeID = plan.store.isInMemory ? "in-memory"
      : try LocalCookingWorkScope.storeIdentity(
        for: container.persistentStoreCoordinator.persistentStores.compactMap(\.url))
    let scope = ownerID.rawValue + "." + storeID
    let defaults: UserDefaults
    if plan.store.isInMemory {
      guard let isolated = UserDefaults(suiteName: "organization-testing." + UUID().uuidString) else {
        throw CocoaError(.fileWriteUnknown)
      }
      defaults = isolated
    } else { defaults = .standard }
    let repository = CoreDataRecipeOrganizationRepository(modelContainer: container)
    model = RecipeOrganizationModel(repository: repository, kitchenID: kitchenID, scope: scope,
      preferences: preferences.organizationPreferences(scope: scope, kitchenID: kitchenID), defaults: defaults)
    let history = try OrganizationHistoryRegistry(repository: repository, organization: model, ownerID: ownerID,
      storeID: scope, kitchenID: kitchenID,
      directory: OrganizationHistoryRegistry.directory(ownerID: ownerID, storeID: scope,
        kitchenID: kitchenID, inMemory: plan.store.isInMemory))
    self.history = history
    model.installOrganizationChangeHandler { [weak history] in history?.requestReconciliation() }
  }
}
