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
  struct HistoryAdmissionScope: Sendable {
    let generation: UUID
    let sceneID: UUID?
  }

  private(set) var revision = 0
  private let core: PreparedCore
  private let sessionModel: CookingSessionPresentationModel
  private let recipeSpotlight: RecipeSpotlight?
  private let cloudAuthority: KitchenOwnerIdentity.CloudAuthority?
  @ObservationIgnored private var storeOwnerIsValid = true {
    didSet {
      if storeOwnerIsValid != oldValue { sessionModel.delivery.checkHistory() }
    }
  }
  @ObservationIgnored private var ownerEpoch: UInt64 = 0
  private var cloudVerification: KitchenOwnerIdentity.CloudVerification {
    didSet {
      if cloudVerification != oldValue { sessionModel.delivery.checkHistory() }
    }
  }
  @ObservationIgnored private var cloudOwnerCheck: Task<Void, Never>?
  @ObservationIgnored private var ownerObservers: [NSObjectProtocol] = []
  @ObservationIgnored private var historyWaiters:
    [UUID: (scope: HistoryAdmissionScope, continuation: CheckedContinuation<Bool, Never>)] = [:]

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
        Task { @MainActor in await self?.revalidateOwner() }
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
    guard storeOwnerIsValid, nativeOwnerIsAdmitted else { return nil }
    return ownerEpoch
  }

  @discardableResult
  func perform() -> Bool {
    guard nativeOwnerIsAdmitted, reconcileOwner() else { return false }
    refreshPreparedGraph()
    return true
  }

  private func refreshPreparedGraph() {
    performExternalStoreRefresh(libraryModel: core.libraryModel,
      sessionRepository: core.cookingSessionRepository, sessionModel: sessionModel)
    core.smartFolders.refresh()
    core.organizationHistory.requestReconciliation()
    refreshSpotlight()
    revision &+= 1
  }

  /// Known rejection keeps the retained native graph closed to authoring and automatic delivery.
  var nativeOwnerIsAdmitted: Bool { cloudVerification != .rejected }

  func waitForNativeOwnerAdmission(in scope: HistoryAdmissionScope,
                                   whileScopeIsLive: @MainActor () -> Bool) async -> Bool {
    let id = UUID()
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        if Task.isCancelled || !whileScopeIsLive() {
          continuation.resume(returning: false)
        } else if nativeOwnerIsAdmitted {
          continuation.resume(returning: true)
        } else {
          historyWaiters[id] = (scope, continuation)
        }
      }
    } onCancel: {
      Task { @MainActor [weak self] in
        self?.historyWaiters.removeValue(forKey: id)?.continuation.resume(returning: false)
      }
    }
  }

  func cancelHistoryAdmission(generation: UUID, sceneID: UUID? = nil) {
    let retired = historyWaiters.filter { _, waiter in
      waiter.scope.generation == generation && (sceneID == nil || waiter.scope.sceneID == sceneID)
    }
    for id in retired.keys {
      historyWaiters.removeValue(forKey: id)?.continuation.resume(returning: false)
    }
  }

  private func reopenNativeOwnerAdmission() {
    cloudVerification = .verified
    let waiting = historyWaiters.values
    historyWaiters.removeAll()
    for waiter in waiting { waiter.continuation.resume(returning: true) }
    core.organizationHistory.resumeRetainedDraftWork()
    refreshPreparedGraph()
  }

  /// Rechecks the owner on activation or when the unavailable surface requests a retry.
  func revalidateOwner() async {
    if cloudOwnerCheck == nil {
      if let cloudAuthority {
        recipeSpotlight?.suspend(core.libraryModel)
        verifyCloudOwner(using: cloudAuthority)
      } else if reconcileOwner() {
        if nativeOwnerIsAdmitted {
          refreshSpotlight()
        } else {
          reopenNativeOwnerAdmission()
        }
      }
    }
    await cloudOwnerCheck?.value
  }

  private func reconcileOwner() -> Bool {
    do {
      try reconcileKitchenOwnership(repository: core.recipeRepository,
        ownerID: core.ownerID, locale: core.locale)
      storeOwnerIsValid = true
      return true
    } catch KitchenMemoryPersistenceError.kitchenOwnedByAnotherOwner(_) {
      rejectOwner(using: cloudAuthority)
    } catch {
      ownerEpoch &+= 1
      recipeSpotlight?.retire(core.libraryModel)
    }
    storeOwnerIsValid = false
    return false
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
    rejectOwner(using: cloudAuthority)
    cloudOwnerCheck?.cancel()
    verifyCloudOwner(using: cloudAuthority)
  }

  private func rejectOwner(using authority: KitchenOwnerIdentity.CloudAuthority?) {
    cloudVerification = .rejected
    ownerEpoch &+= 1
    recipeSpotlight?.retire(core.libraryModel)
    authority?.reject()
  }

  private func verifyCloudOwner(using authority: KitchenOwnerIdentity.CloudAuthority) {
    let expectedOwner = core.ownerID
    cloudOwnerCheck = Task { [weak self] in
      let verification: KitchenOwnerIdentity.CloudVerification
      do {
        let observedOwner = try await authority.resolveOwner()
        verification = observedOwner == expectedOwner ? .verified : .rejected
      } catch {
        verification = .init(error: error)
      }
      guard let self, !Task.isCancelled else { return }
      cloudOwnerCheck = nil
      switch verification {
      case .rejected:
        rejectOwner(using: authority)
      case .unverified:
        if nativeOwnerIsAdmitted { cloudVerification = .unverified }
        recipeSpotlight?.retire(core.libraryModel)
      case .verified:
        let wasRejected = !nativeOwnerIsAdmitted
        guard reconcileOwner() else { return }
        do {
          try authority.confirm()
          if wasRejected {
            reopenNativeOwnerAdmission()
          } else {
            cloudVerification = .verified
            refreshSpotlight()
          }
        } catch {
          rejectOwner(using: authority)
        }
      }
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
  repository: CoreDataRecipeRepository,
  ownerID: KitchenOwner.ID,
  locale: Locale = .current
) throws {
  _ = try KitchenBootstrapService(repository: repository).prepareInitialKitchenWithStatus(
    named: LocalizedStringResource.kitchenDefaultName.localized(for: locale), ownerID: ownerID)
}

/// Refreshes feature read models after the caller reconciles Kitchen ownership.
///
/// Session queries use a repository-owned Core Data context, so replace that
/// read context before retrying commands and rebuilding Session presentation.
/// Early notifications leave feature initialization to the shell's first load.
@MainActor
func performExternalStoreRefresh(
  libraryModel: RecipeLibraryModel,
  sessionRepository: CoreDataCookingSessionRepository,
  sessionModel: CookingSessionPresentationModel
) {
  libraryModel.reloadAfterExternalStoreChange()
  sessionRepository.refreshFromPersistentStore()
  sessionModel.reloadAfterExternalStoreChange()
}
