// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CloudKit
import Foundation
import KitchenKit

struct KitchenOwnerIdentity {
  enum CloudVerification: Equatable {
    case verified
    case unverified
    case rejected

    init(error: Error) {
      self = (error as? CKError)?.code == .notAuthenticated ? .rejected : .unverified
    }
  }

  struct CloudAuthority {
    let containerIdentifier: String
    let owner: KitchenOwner.ID
    let preferences: UserDefaults
    let eligibilityStore: CloudOwnerEligibilityStore
    let verificationAtLaunch: CloudVerification
    let resolveOwner: @MainActor () async throws -> KitchenOwner.ID

    func confirm() throws {
      try eligibilityStore.confirm(containerIdentifier: containerIdentifier, ownerID: owner)
      if preferences.string(forKey: KitchenOwnerIdentity.defaultsKey) != owner.rawValue {
        preferences.set(owner.rawValue, forKey: KitchenOwnerIdentity.defaultsKey)
      }
    }

    func reject() {
      KitchenOwnerIdentity.reject(owner, in: containerIdentifier,
        preferences: preferences, eligibilityStore: eligibilityStore)
    }
  }

  let id: KitchenOwner.ID
  let cloudAuthority: CloudAuthority?
  private static let defaultsKey = "KitchenMemory.kitchenOwnerID"

  static func resolve(
    plan: AppLaunchPlan,
    inputs: AppLaunchInputs
  ) async throws -> Self {
    if plan.store.isInMemory {
      return Self(id: .init(rawValue: "testing:personal-kitchen-owner"), cloudAuthority: nil)
    }
    if inputs.buildEnvironment.synchronizesWithPersonalCloud,
      let containerIdentifier = inputs.infoDictionary[AppLaunchInputs.cloudKitContainerInfoKey]
        as? String {
      let resolver = CloudKitKitchenOwnerIDResolver(containerIdentifier: containerIdentifier)
      return try await resolveCloudOwner(
        containerIdentifier: containerIdentifier, preferences: .standard, eligibilityStore: .deviceLocal,
        ownerID: { try await resolver.ownerID() }
      )
    }
    if let cached = UserDefaults.standard.string(forKey: defaultsKey) {
      return Self(id: .init(rawValue: cached), cloudAuthority: nil)
    }
    let ownerID = KitchenOwner.ID(rawValue: "local:\(UUID().uuidString)")
    UserDefaults.standard.set(ownerID.rawValue, forKey: defaultsKey)
    return Self(id: ownerID, cloudAuthority: nil)
  }

  static func resolveCloudOwner(
    containerIdentifier: String,
    preferences: UserDefaults,
    eligibilityStore: CloudOwnerEligibilityStore,
    ownerID: @escaping @MainActor () async throws -> KitchenOwner.ID
  ) async throws -> Self {
    let lookup: Result<KitchenOwner.ID, Error>
    do { lookup = .success(try await ownerID()) } catch { lookup = .failure(error) }
    let cached = preferences.string(forKey: defaultsKey).map { KitchenOwner.ID(rawValue: $0) }

    let id: KitchenOwner.ID
    let verification: CloudVerification
    switch lookup {
    case .success(let observed):
      id = observed
      if let cached, cached != id {
        reject(cached, in: containerIdentifier, preferences: preferences, eligibilityStore: eligibilityStore)
      }
      // A late rejection still revokes offline eligibility. Only an active
      // startup attempt may record a new confirmation or use a cached owner.
      try Task.checkCancellation()
      do {
        try eligibilityStore.confirm(containerIdentifier: containerIdentifier, ownerID: id)
        preferences.set(id.rawValue, forKey: defaultsKey)
        verification = .verified
      } catch {
        reject(id, in: containerIdentifier, preferences: preferences, eligibilityStore: eligibilityStore)
        verification = .rejected
      }
    case .failure(let error):
      if let cached, CloudVerification(error: error) == .rejected {
        reject(cached, in: containerIdentifier, preferences: preferences, eligibilityStore: eligibilityStore)
      }
      try Task.checkCancellation()
      guard let cached else { throw error }
      id = cached
      verification = eligibilityStore.permitsOfflineAccess(containerIdentifier: containerIdentifier, ownerID: id)
        ? .unverified : .rejected
    }
    return Self(id: id, cloudAuthority: CloudAuthority(
      containerIdentifier: containerIdentifier, owner: id, preferences: preferences, eligibilityStore: eligibilityStore,
      verificationAtLaunch: verification, resolveOwner: ownerID
    ))
  }

  private static func reject(
    _ owner: KitchenOwner.ID, in containerIdentifier: String, preferences: UserDefaults,
    eligibilityStore: CloudOwnerEligibilityStore
  ) {
    guard !eligibilityStore.reject(containerIdentifier: containerIdentifier, ownerID: owner),
          preferences.string(forKey: defaultsKey) == owner.rawValue else { return }
    preferences.removeObject(forKey: defaultsKey)
    // Flush the independent fallback revocation before returning when possible.
    // The active graph stays locked even if both storage locations fail.
    _ = preferences.synchronize()
  }
}
