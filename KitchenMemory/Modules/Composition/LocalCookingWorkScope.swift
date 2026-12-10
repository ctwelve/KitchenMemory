// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import CryptoKit
import Foundation
import KitchenKit

/// Device-local cooking work belongs to one owner, store, and Kitchen.
nonisolated struct LocalCookingWorkScope {
  @MainActor
  static func storeIdentity(for container: NSPersistentContainer, inMemory: Bool) throws -> String {
    if inMemory { return "in-memory" }
    return try storeIdentity(for: container.persistentStoreCoordinator.persistentStores.compactMap(\.url))
  }

  @MainActor
  static func storeIdentity(for urls: [URL]) throws -> String {
    try ManagedStoreIdentity.read(at: urls)
  }

  let timerFile: URL
  let photoDirectory: URL
  let plannedStartFile: URL
  let notificationNamespace: String
  let defaultsNamespace: String

  init(ownerID: KitchenOwner.ID, storeID: String, kitchenID: Kitchen.ID, baseURL: URL) {
    var identity = Data()
    for value in [ownerID.rawValue, storeID, kitchenID.rawValue.uuidString] {
      let bytes = Data(value.utf8)
      identity.append(contentsOf: "\(bytes.count):".utf8)
      identity.append(bytes)
    }
    let digest = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
    let directory = baseURL.appending(path: "LocalCookingWork", directoryHint: .isDirectory)
      .appending(path: digest, directoryHint: .isDirectory)
    timerFile = directory.appending(path: "CookingTimers.json", directoryHint: .notDirectory)
    photoDirectory = directory.appending(path: "SessionPhotoStaging", directoryHint: .isDirectory)
    plannedStartFile = directory.appending(path: "PendingPlannedStart.json", directoryHint: .notDirectory)
    notificationNamespace = "KitchenMemory.cookingTimer.\(digest)."
    defaultsNamespace = "KitchenMemory.localCookingWork.\(digest)"
  }
}
