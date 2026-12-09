// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation
import SwiftData

@Model final class SmartFolderEvidenceRecord {
  var id: UUID = UUID()
  var folderID: UUID = UUID()
  var kitchenID: UUID = UUID()
  var formatVersion: Int = 1
  var payload: Data = Data()
  var digest: Data = Data()

  init(_ operation: SmartFolderOperation, in kitchenID: Kitchen.ID) throws {
    self.id = operation.id.rawValue
    self.folderID = operation.folderID.rawValue
    self.kitchenID = kitchenID.rawValue
    payload = try OrganizationCoding.encode(operation)
    digest = Data(SHA256.hash(data: payload))
  }

  func operation() throws -> SmartFolderOperation {
    guard formatVersion == 1, digest == Data(SHA256.hash(data: payload)) else {
      throw SmartFolderError.invalidEvidence
    }
    let result = try JSONDecoder().decode(SmartFolderOperation.self, from: payload)
    guard result.id.rawValue == id, result.folderID.rawValue == folderID else {
      throw SmartFolderError.invalidEvidence
    }
    return result
  }
}
