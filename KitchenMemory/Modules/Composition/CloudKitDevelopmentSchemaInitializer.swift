// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

#if DEVELOP && os(macOS)
import CoreData
import Foundation
import KitchenKit

/// Explicit Development-only schema administration. Normal launches never initialize a schema.
enum CloudKitDevelopmentSchemaInitializer {
  /// Loads the same model and private store as the application and unloads it after initialization.
  static func initialize(containerIdentifier: String) throws {
    try autoreleasepool {
      let container = try KitchenMemorySchema.makeContainer(
        synchronization: .personalCloud(containerIdentifier: containerIdentifier)
      )
      let coordinator = container.persistentStoreCoordinator
      try container.initializeCloudKitSchema()
      for store in coordinator.persistentStores { try coordinator.remove(store) }
    }
  }
}
#endif
