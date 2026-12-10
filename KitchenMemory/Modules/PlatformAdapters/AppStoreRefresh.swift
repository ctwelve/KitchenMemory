// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CloudKit
import Foundation
import KitchenKit
import Observation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One ownership-reconciled refresh for live notifications and explicit invalidation.
@MainActor
@Observable
final class AppStoreRefresh {
  private(set) var revision = 0
  private let core: PreparedCore
  private let sessionModel: CookingSessionPresentationModel
  private let recipeSpotlight: RecipeSpotlight?
  private let cloudAuthority: KitchenOwnerIdentity.CloudAuthority?
  @ObservationIgnored private var storeOwnerIsValid = true
  @ObservationIgnored private var ownerEpoch: UInt64 = 0
  @ObservationIgnored private var cloudVerification: KitchenOwnerIdentity.CloudVerification
  @ObservationIgnored private var cloudOwnerCheck: Task<Void, Never>?
  @ObservationIgnored private var ownerObservers: [NSObjectProtocol] = []

  init(
    core: PreparedCore, sessionModel: CookingSessionPresentationModel,
    recipeSpotlight: RecipeSpotlight? = nil, cloudAuthority: KitchenOwnerIdentity.CloudAuthority? = nil,
    observesApplicationActivation: Bool = false
  ) {
    self.core = core
    self.sessionModel = sessionModel
    self.recipeSpotlight = recipeSpotlight
    self.cloudAuthority = cloudAuthority
    cloudVerification = cloudAuthority?.verificationAtLaunch ?? .verified
    recipeSpotlight?.follow(core.libraryModel, ownerIsValidated: cloudVerification == .verified)

    if cloudAuthority != nil {
      ownerObservers.append(NotificationCenter.default.addObserver(
        forName: .CKAccountChanged, object: nil, queue: nil
      ) { [weak self] _ in
        Task { @MainActor in self?.accountChanged() }
      })
    }
    if observesApplicationActivation, recipeSpotlight != nil || cloudAuthority != nil {
#if os(macOS)
      let activation = NSApplication.didBecomeActiveNotification
#else
      let activation = UIApplication.didBecomeActiveNotification
#endif
      ownerObservers.append(NotificationCenter.default.addObserver(
        forName: activation, object: nil, queue: nil
      ) { [weak self] _ in
        Task { @MainActor in self?.revalidateOwnerOnActivation() }
      })
    }
  }

  isolated deinit {
    cloudOwnerCheck?.cancel()
    for observer in ownerObservers { NotificationCenter.default.removeObserver(observer) }
  }

  /// Integrations can use the bootstrap owner's local evidence while offline.
  /// A known account transition or failed store reconciliation invalidates an
  /// outstanding action even if this graph later recovers.
  var validatedOwnerEpoch: UInt64? {
    guard storeOwnerIsValid, cloudVerification != .rejected else { return nil }
    return ownerEpoch
  }

  @discardableResult
  func perform() -> Bool {
    guard reconcileOwner() else { return false }
    performExternalStoreRefresh(libraryModel: core.libraryModel,
      sessionRepository: core.cookingSessionRepository, sessionModel: sessionModel)
    core.smartFolders.refresh()
    core.organizationHistory.requestReconciliation()
    refreshSpotlight()
    revision &+= 1
    return true
  }

  /// An activation can expose an account change that arrived while suspended.
  private func revalidateOwnerOnActivation() {
    guard cloudOwnerCheck == nil else { return }
    if let cloudAuthority {
      recipeSpotlight?.suspend(core.libraryModel)
      verifyCloudOwner(using: cloudAuthority.resolver)
    } else if reconcileOwner() {
      refreshSpotlight()
    }
  }

  private func reconcileOwner() -> Bool {
    storeOwnerIsValid = (try? reconcileKitchenOwnership(repository: core.recipeRepository,
      ownerID: core.ownerID, locale: core.locale)) != nil
    if !storeOwnerIsValid {
      ownerEpoch &+= 1
      recipeSpotlight?.retire(core.libraryModel)
    }
    return storeOwnerIsValid
  }

  private func refreshSpotlight() {
    guard cloudOwnerCheck == nil else { return }
    if cloudVerification == .verified {
      recipeSpotlight?.resume(core.libraryModel)
    } else {
      recipeSpotlight?.retire(core.libraryModel)
    }
  }

  private func accountChanged() {
    guard let cloudAuthority else { return }
    cloudVerification = .rejected
    ownerEpoch &+= 1
    recipeSpotlight?.retire(core.libraryModel)
    cloudOwnerCheck?.cancel()
    verifyCloudOwner(using: cloudAuthority.resolver)
  }

  private func verifyCloudOwner(using resolver: CloudKitKitchenOwnerIDResolver) {
    let expectedOwner = core.ownerID
    cloudOwnerCheck = Task { [weak self] in
      let verification: KitchenOwnerIdentity.CloudVerification
      do {
        let observedOwner = try await resolver.ownerID()
        verification = observedOwner == expectedOwner ? .verified : .rejected
      } catch {
        verification = .init(error: error)
      }
      guard let self, !Task.isCancelled else { return }
      cloudOwnerCheck = nil
      if verification == .rejected { ownerEpoch &+= 1 }
      // A temporary lookup failure cannot restore a previously rejected owner.
      if verification != .unverified || cloudVerification != .rejected {
        cloudVerification = verification
      }
      guard cloudVerification == .verified else {
        recipeSpotlight?.retire(core.libraryModel)
        return
      }
      if reconcileOwner() { refreshSpotlight() }
    }
  }
}

/// Connects managed-store invalidation to the prepared graph for personal-cloud launches.
///
/// KitchenKit's observer receives Core Data remote-change notifications and
/// hops to the main actor before invoking this closure. A notification means
/// reads may be stale, not that a specific intention was accepted or that cloud
/// synchronization completed. ``PreparedApp`` retains the observer and its graph.
@MainActor
func makePersistentStoreChangeObserver(
  plan: AppLaunchPlan,
  refresh: AppStoreRefresh,
  notificationCenter: NotificationCenter = .default,
  afterRefresh: @escaping () -> Void = {}
) -> PersistentStoreChangeObserver? {
  guard plan.store.personalCloudContainerIdentifier != nil else { return nil }
  return PersistentStoreChangeObserver(notificationCenter: notificationCenter) {
    if refresh.perform() { afterRefresh() }
  }
}

@MainActor
func reconcileKitchenOwnership(
  repository: SwiftDataRecipeRepository,
  ownerID: KitchenOwner.ID,
  locale: Locale = .current
) throws {
  _ = try KitchenBootstrapService(repository: repository).prepareInitialKitchenWithStatus(
    named: LocalizedStringResource.kitchenDefaultName.localized(for: locale), ownerID: ownerID)
}

/// Refreshes feature read models after the caller reconciles Kitchen ownership.
///
/// Session queries use a repository-owned SwiftData context, so replace that
/// read context before retrying commands and rebuilding Session presentation.
/// Early notifications leave feature initialization to the shell's first load.
@MainActor
func performExternalStoreRefresh(
  libraryModel: RecipeLibraryModel,
  sessionRepository: SwiftDataCookingSessionRepository,
  sessionModel: CookingSessionPresentationModel
) {
  libraryModel.reloadAfterExternalStoreChange()
  sessionRepository.refreshFromPersistentStore()
  sessionModel.reloadAfterExternalStoreChange()
}
