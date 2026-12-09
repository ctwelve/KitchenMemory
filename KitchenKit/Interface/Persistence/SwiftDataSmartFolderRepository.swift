// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

@MainActor
public final class SwiftDataSmartFolderRepository: SmartFolderRepository {
  private let container: ModelContainer

  public init(modelContainer: ModelContainer) { container = modelContainer }

  public func append(_ operation: SmartFolderOperation, in kitchenID: Kitchen.ID) throws {
    let context = ModelContext(container)
    let id = operation.id.rawValue
    let matches = try context.fetch(FetchDescriptor<SmartFolderEvidenceRecord>(predicate: #Predicate { $0.id == id }))
    if !matches.isEmpty {
      guard try matches.allSatisfy({ try $0.kitchenID == kitchenID.rawValue && $0.operation() == operation })
      else { throw SmartFolderError.operationCollision }
      return
    }
    context.insert(try SmartFolderEvidenceRecord(operation, in: kitchenID))
    try context.save()
  }

  public func operation(id: SmartFolderOperation.ID, in kitchenID: Kitchen.ID) throws -> SmartFolderOperation? {
    let key = id.rawValue
    let kitchen = kitchenID.rawValue
    let rows = try ModelContext(container).fetch(FetchDescriptor<SmartFolderEvidenceRecord>(
      predicate: #Predicate { $0.id == key && $0.kitchenID == kitchen }
    ))
    guard let first = try rows.first?.operation() else { return nil }
    guard try rows.dropFirst().allSatisfy({ try $0.operation() == first }) else {
      throw SmartFolderError.operationCollision
    }
    return first
  }

  public func operations(in kitchenID: Kitchen.ID) throws -> [SmartFolder.ID: [SmartFolderOperation]] {
    let key = kitchenID.rawValue
    let records = try ModelContext(container).fetch(FetchDescriptor<SmartFolderEvidenceRecord>(
      predicate: #Predicate { $0.kitchenID == key }
    ))
    return try Dictionary(grouping: records) { SmartFolder.ID(rawValue: $0.folderID) }
      .mapValues { try $0.map { try $0.operation() } }
  }

  public func operations(for id: SmartFolder.ID, in kitchenID: Kitchen.ID) throws -> [SmartFolderOperation] {
    let kitchen = kitchenID.rawValue
    let folder = id.rawValue
    return try ModelContext(container).fetch(FetchDescriptor<SmartFolderEvidenceRecord>(
      predicate: #Predicate { $0.kitchenID == kitchen && $0.folderID == folder }
    )).map { try $0.operation() }
  }
}
