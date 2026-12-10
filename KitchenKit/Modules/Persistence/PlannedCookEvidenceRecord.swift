// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation
import SwiftData

/// Scalar routing and a versioned immutable document. Ownership can be rehomed by the existing Kitchen convergence.
@Model final class PlannedCookEvidenceRecord {
  var id: UUID = UUID()
  var planID: UUID = UUID()
  var recipeID: UUID = UUID()
  var kitchenID: UUID = UUID()
  var formatVersion: Int = 1
  var payloadData: Data = Data()
  var payloadDigest: Data = Data()

  init(_ operation: PlannedCookOperation, in kitchenID: Kitchen.ID) throws {
    id = operation.id.rawValue
    planID = operation.planID.rawValue
    recipeID = operation.recipeID.rawValue
    self.kitchenID = kitchenID.rawValue
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    payloadData = try encoder.encode(operation)
    payloadDigest = Data(SHA256.hash(data: payloadData))
  }

  func operation() throws -> PlannedCookOperation {
    guard formatVersion == 1, Data(SHA256.hash(data: payloadData)) == payloadDigest else {
      throw PlannedCookError.invalidRetainedEvidence
    }
    let value = try JSONDecoder().decode(PlannedCookOperation.self, from: payloadData)
    guard value.id.rawValue == id, value.planID.rawValue == planID, value.recipeID.rawValue == recipeID else {
      throw PlannedCookError.invalidRetainedEvidence
    }
    return value
  }
}
