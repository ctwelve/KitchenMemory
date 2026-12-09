// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

/// The independently synchronized private payload. Photo Facts carry its logical reference.
@Model final class SessionPhotoPayloadRecord {
  var kitchenID: UUID = UUID()
  var sessionID: UUID = UUID()
  var photoID: UUID = UUID()
  var digest: Data = Data()
  @Attribute(.externalStorage) var jpeg: Data?

  init(_ evidence: SessionPhotoPayloadEvidence) {
    kitchenID = evidence.kitchenID.rawValue
    sessionID = evidence.sessionID.rawValue
    photoID = evidence.photoID.rawValue
    digest = evidence.digest
    jpeg = evidence.jpeg
  }
}
