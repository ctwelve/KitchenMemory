// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

/// One current model selection for ordinary stores and explicit schema administration.
typealias CurrentKitchenMemorySchema = KitchenMemorySchemaV10

/// Selects whether a durable Kitchen Memory store participates in personal sync.
///
/// This is deliberately a persistence concern. Domain values and repository
/// callers never need to know whether CloudKit moves their records between
/// devices, and a future shared-Kitchen adapter can use a different mechanism.
public enum KitchenMemoryStoreSynchronization: Equatable, Sendable {
  /// Uses local SwiftData persistence with managed CloudKit transport explicitly disabled.
  case localOnly
  /// Uses the named container's private CloudKit database with the default durable store.
  case personalCloud(containerIdentifier: String)
}

/// Invalid combinations of durable-store location and synchronization policy.
public enum KitchenMemorySchemaError: Error, Equatable {
  /// Personal cloud was requested for an in-memory or explicitly located store, which is unsupported.
  case cloudRequiresDefaultStore
}

/// The versioned SwiftData schema and container factory used by application adapters.
///
/// Domain and Logic callers should depend on repository protocols rather than
/// using this persistence entry point directly.
public enum KitchenMemorySchema {
  /// Creates an in-memory test container or the app's durable container.
  ///
  /// Tests and explicitly located stores remain local. The application opts its
  /// standard durable store into private CloudKit synchronization at its
  /// composition root rather than making cloud behavior an implicit framework
  /// default.
  public static func makeContainer(
    inMemory: Bool = false,
    storeURL: URL? = nil,
    synchronization: KitchenMemoryStoreSynchronization = .localOnly
  ) throws -> ModelContainer {
    let schema = Schema(versionedSchema: CurrentKitchenMemorySchema.self)
    let configuration = try makeConfiguration(
      schema: schema,
      inMemory: inMemory,
      storeURL: storeURL,
      synchronization: synchronization
    )
    return try ModelContainer(
      for: schema,
      migrationPlan: KitchenMemoryMigrationPlan.self,
      configurations: [configuration]
    )
  }

  static func makeConfiguration(
    schema: Schema,
    inMemory: Bool,
    storeURL: URL?,
    synchronization: KitchenMemoryStoreSynchronization
  ) throws -> ModelConfiguration {
    let cloudKitDatabase: ModelConfiguration.CloudKitDatabase
    switch synchronization {
    case .localOnly:
      cloudKitDatabase = .none
    case let .personalCloud(containerIdentifier):
      guard !inMemory, storeURL == nil else {
        throw KitchenMemorySchemaError.cloudRequiresDefaultStore
      }
      cloudKitDatabase = .private(containerIdentifier)
    }

    if let storeURL {
      return ModelConfiguration(
        "KitchenMemory",
        schema: schema,
        url: storeURL,
        cloudKitDatabase: cloudKitDatabase
      )
    }
    return ModelConfiguration(
      "KitchenMemory",
      schema: schema,
      isStoredInMemoryOnly: inMemory,
      cloudKitDatabase: cloudKitDatabase
    )
  }
}
