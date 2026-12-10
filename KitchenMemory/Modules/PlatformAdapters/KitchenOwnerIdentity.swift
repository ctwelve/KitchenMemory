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
    let resolver: CloudKitKitchenOwnerIDResolver
    let verificationAtLaunch: CloudVerification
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
      return try await resolveCloudOwner(containerIdentifier: containerIdentifier)
    }
    if let cached = UserDefaults.standard.string(forKey: defaultsKey) {
      return Self(id: .init(rawValue: cached), cloudAuthority: nil)
    }
    let ownerID = KitchenOwner.ID(rawValue: "local:\(UUID().uuidString)")
    UserDefaults.standard.set(ownerID.rawValue, forKey: defaultsKey)
    return Self(id: ownerID, cloudAuthority: nil)
  }

  private static func resolveCloudOwner(
    containerIdentifier: String
  ) async throws -> Self {
    let resolver = CloudKitKitchenOwnerIDResolver(containerIdentifier: containerIdentifier)
    do {
      let ownerID = try await resolver.ownerID()
      UserDefaults.standard.set(ownerID.rawValue, forKey: defaultsKey)
      return Self(id: ownerID, cloudAuthority: CloudAuthority(resolver: resolver, verificationAtLaunch: .verified))
    } catch {
      guard let cached = UserDefaults.standard.string(forKey: defaultsKey) else {
        throw error
      }
      return Self(id: .init(rawValue: cached),
        cloudAuthority: CloudAuthority(resolver: resolver, verificationAtLaunch: .init(error: error)))
    }
  }
}
