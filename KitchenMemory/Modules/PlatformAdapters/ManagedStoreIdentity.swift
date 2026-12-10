// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import Foundation

/// Physical store identity survives transport changes and movement of the app container.
@MainActor
enum ManagedStoreIdentity {
  static func read(at urls: [URL]) throws -> String {
    guard !urls.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    let identifiers = try urls.map { url in
      let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
        ofType: NSSQLiteStoreType, at: url, options: nil)
      guard let identifier = metadata[NSStoreUUIDKey] as? String, !identifier.isEmpty else {
        throw CocoaError(.fileReadCorruptFile)
      }
      return identifier
    }
    return "persistent:" + Set(identifiers).sorted().joined(separator: ",")
  }
}
