// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation
import KitchenKit

/// Keeps offline admission separate from the cached identity used to find a Kitchen.
@MainActor
final class CloudOwnerEligibilityStore {
  static let deviceLocal = CloudOwnerEligibilityStore(directory: URL.applicationSupportDirectory
    .appending(path: "CloudOwnerEligibility", directoryHint: .isDirectory))

  private static let authorized = Data("verified".utf8)
  private static let rejected = Data("rejected".utf8)
  private let directory: URL
  private var rejectedInProcess: Set<URL> = []

  init(directory: URL) { self.directory = directory }

  func permitsOfflineAccess(containerIdentifier: String, ownerID: KitchenOwner.ID) -> Bool {
    let file = fileURL(containerIdentifier: containerIdentifier, ownerID: ownerID)
    return !rejectedInProcess.contains(file) && (try? Data(contentsOf: file)) == Self.authorized
  }

  /// Called only after a direct identity check for this exact owner and container.
  func confirm(containerIdentifier: String, ownerID: KitchenOwner.ID) throws {
    guard !permitsOfflineAccess(containerIdentifier: containerIdentifier, ownerID: ownerID) else { return }
    let file = fileURL(containerIdentifier: containerIdentifier, ownerID: ownerID)
    try write(Self.authorized, to: file)
    rejectedInProcess.remove(file)
  }

  /// Reports whether a fresh process can safely disregard the previous receipt.
  func reject(containerIdentifier: String, ownerID: KitchenOwner.ID) -> Bool {
    let file = fileURL(containerIdentifier: containerIdentifier, ownerID: ownerID)
    rejectedInProcess.insert(file)
    do {
      try write(Self.rejected, to: file)
      return true
    } catch {
      // Remove only a recognized authorization. An unreadable file may
      // contain one, so let the caller revoke its independent cached owner.
      do {
        if try Data(contentsOf: file) == Self.authorized {
          try FileManager.default.removeItem(at: file)
        }
        return true
      } catch let readError as CocoaError
        where readError.code == .fileReadNoSuchFile || readError.code == .fileNoSuchFile {
        return true
      } catch {
        return false
      }
    }
  }

  private func write(_ data: Data, to file: URL) throws {
    var directory = directory
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var resources = URLResourceValues()
    resources.isExcludedFromBackup = true
    try directory.setResourceValues(resources)
    try data.write(to: file, options: .atomic)
  }

  private func fileURL(containerIdentifier: String, ownerID: KitchenOwner.ID) -> URL {
    let scope = "\(containerIdentifier.utf8.count):\(containerIdentifier)\(ownerID.rawValue)"
    let digest = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
    return directory.appending(path: digest, directoryHint: .notDirectory)
  }
}
