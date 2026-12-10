// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import Foundation
import KitchenKit

/// Linked only into the standalone tools. Inspection never opens a persistent store.
enum SchemaInspection {
  enum InspectionError: Error { case missingOrAmbiguousVersion }

  static func version(_ model: NSManagedObjectModel) throws -> String {
    guard model.versionIdentifiers.count == 1,
          let identifier = model.versionIdentifiers.first as? String, !identifier.isEmpty
    else { throw InspectionError.missingOrAmbiguousVersion }
    return identifier
  }

  static func printCurrent() throws {
    let data = try JSONSerialization.data(
      withJSONObject: report(KitchenMemorySchema.loadModel()), options: [.sortedKeys]
    )
    print(String(decoding: data, as: UTF8.self))
  }

  static func report(_ model: NSManagedObjectModel) throws -> [String: Any] {
    [
      "version": try version(model),
      "entities": model.entitiesByName.keys.sorted().compactMap { name in
        model.entitiesByName[name].map(entityReport)
      },
    ]
  }

  private static func entityReport(_ entity: NSEntityDescription) -> [String: Any] {
    let fields = entity.attributesByName.values.sorted { $0.name < $1.name }.map { attribute in
      [
        "name": attribute.name,
        "type": attribute.attributeType.rawValue,
        "renamingIdentifier": attribute.renamingIdentifier ?? "",
        "optional": attribute.isOptional,
        "default": defaultValue(attribute.defaultValue),
        "external": attribute.allowsExternalBinaryDataStorage,
        "encrypted": attribute.allowsCloudEncryption,
      ] as [String: Any]
    }
    let relationships = entity.relationshipsByName.values.sorted { $0.name < $1.name }.map { relationship in
      [
        "name": relationship.name,
        "destination": relationship.destinationEntity?.name ?? "",
        "inverse": relationship.inverseRelationship?.name ?? "",
        "optional": relationship.isOptional,
        "ordered": relationship.isOrdered,
        "minimum": relationship.minCount,
        "maximum": relationship.maxCount,
        "deleteRule": relationship.deleteRule.rawValue,
      ] as [String: Any]
    }
    let indexes = entity.indexes.sorted { $0.name < $1.name }.map { index in
      [
        "name": index.name,
        "elements": index.elements.map {
          [
            "property": $0.propertyName ?? "",
            "ascending": $0.isAscending,
            "collation": $0.collationType.rawValue,
          ] as [String: Any]
        },
        "predicate": index.partialIndexPredicate?.predicateFormat ?? "",
      ] as [String: Any]
    }
    return [
      "name": entity.name ?? "",
      "versionHash": entity.versionHash.base64EncodedString(),
      "fields": fields,
      "relationships": relationships,
      "indexes": indexes,
      "uniquenessConstraints": entity.uniquenessConstraints.count,
    ]
  }

  private static func defaultValue(_ value: Any?) -> Any {
    switch value {
    case nil: NSNull()
    case let data as Data: data.base64EncodedString()
    case let date as Date: date.timeIntervalSinceReferenceDate
    case let number as NSNumber: number
    case let value?: String(describing: value)
    }
  }
}
