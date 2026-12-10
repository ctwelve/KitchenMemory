// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

@testable import KitchenKit
import CoreData
import Foundation
import SwiftData
import XCTest

// Explicit schema manifests make every intentional alpha change reviewable.
// swiftlint:disable file_length

@MainActor
// swiftlint:disable:next type_body_length
final class KitchenMemorySchemaSynchronizationTests: XCTestCase {
  func testV9AddsOnlySmartFolderOperations() throws {
    let previous = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV8.models))
    let current = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV9.models))
    let added = Set(current.entitiesByName.keys).subtracting(previous.entitiesByName.keys)
    XCTAssertEqual(added, ["SmartFolderEvidenceRecord"])
    let entity = try XCTUnwrap(current.entitiesByName["SmartFolderEvidenceRecord"])
    XCTAssertEqual(Set(entity.attributesByName.keys),
      ["id", "folderID", "kitchenID", "formatVersion", "payload", "digest"])
    XCTAssertTrue(entity.relationshipsByName.isEmpty)
    XCTAssertTrue(entity.uniquenessConstraints.isEmpty)
    for entity in previous.entities {
      XCTAssertEqual(current.entitiesByName[try XCTUnwrap(entity.name)]?.versionHash, entity.versionHash)
    }
  }

  func testV10AddsOnlySessionPhotoPayloads() throws {
    let previous = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV9.models))
    let current = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV10.models))
    let added = Set(current.entitiesByName.keys).subtracting(previous.entitiesByName.keys)
    XCTAssertEqual(added, ["SessionPhotoPayloadRecord"])
    let entity = try XCTUnwrap(current.entitiesByName["SessionPhotoPayloadRecord"])
    XCTAssertEqual(Set(entity.attributesByName.keys),
      ["kitchenID", "sessionID", "photoID", "digest", "jpeg"])
    XCTAssertTrue(entity.relationshipsByName.isEmpty)
    XCTAssertTrue(entity.uniquenessConstraints.isEmpty)
    for entity in previous.entities {
      XCTAssertEqual(current.entitiesByName[try XCTUnwrap(entity.name)]?.versionHash, entity.versionHash)
    }
  }

  func testV8AddsScalarPlannedCookEvidenceWithoutChangingV7Entities() throws {
    let previous = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV7.models))
    let current = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV8.models))
    let expected: Set<String> = [
      "id", "planID", "recipeID", "kitchenID", "formatVersion", "payloadData", "payloadDigest",
    ]
    let record = try XCTUnwrap(current.entitiesByName["PlannedCookEvidenceRecord"])

    XCTAssertEqual(
      Set(current.entitiesByName.keys).subtracting(previous.entitiesByName.keys), ["PlannedCookEvidenceRecord"]
    )
    XCTAssertEqual(Set(record.attributesByName.keys), expected)
    XCTAssertTrue(record.relationshipsByName.isEmpty)
    XCTAssertTrue(record.uniquenessConstraints.isEmpty)
    for entity in previous.entities {
      XCTAssertEqual(current.entitiesByName[try XCTUnwrap(entity.name)]?.versionHash, entity.versionHash)
    }
  }

  func testV7AddsOnlyScalarOrganizationEvidenceAndPreservesV6Entities() throws {
    let previous = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV6.models))
    let current = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV7.models))
    let fields: [String: Set<String>] = [
      "OrganizationActionRecord": [
        "id", "kitchenID", "namespace", "authoredAt", "formatVersion", "payloadData", "payloadDigest",
      ],
      "OrganizationCheckpointRecord": [
        "id", "kitchenID", "namespace", "createdAt", "antiResurrectionUntil",
        "formatVersion", "checkpointData", "checkpointDigest",
      ],
    ]
    XCTAssertEqual(Set(current.entitiesByName.keys).subtracting(previous.entitiesByName.keys), Set(fields.keys))
    for entity in previous.entities {
      XCTAssertEqual(current.entitiesByName[try XCTUnwrap(entity.name)]?.versionHash, entity.versionHash)
    }
    for (name, expected) in fields {
      let entity = try XCTUnwrap(current.entitiesByName[name])
      XCTAssertEqual(Set(entity.attributesByName.keys), expected)
      XCTAssertTrue(entity.relationshipsByName.isEmpty)
      XCTAssertTrue(entity.uniquenessConstraints.isEmpty)
    }
  }

  func testV6AddsOnlyOptionalExternalImagePayloads() throws {
    let old = Set(KitchenMemorySchemaV5.models.map { String(describing: $0) })
    let current = Set(KitchenMemorySchemaV6.models.map { String(describing: $0) })
    XCTAssertEqual(current.subtracting(old), ["RecipeImagePayloadRecord"])
    let model = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV6.models))
    let entity = try XCTUnwrap(model.entitiesByName["RecipeImagePayloadRecord"])
    XCTAssertEqual(Set(entity.attributesByName.keys), ["revisionID", "mediaID", "imageData"])
    XCTAssertTrue(entity.relationshipsByName.isEmpty)
    XCTAssertTrue(entity.uniquenessConstraints.isEmpty)
    XCTAssertTrue(try XCTUnwrap(entity.attributesByName["imageData"]).isOptional)
    XCTAssertTrue(try XCTUnwrap(entity.attributesByName["imageData"]).allowsExternalBinaryDataStorage)
  }

  func testV4AddsOnlyKitchenOwnershipEvidence() throws {
    let v3Names = Set(KitchenMemorySchemaV3.models.map { String(describing: $0) })
    let v4Names = Set(KitchenMemorySchemaV4.models.map { String(describing: $0) })

    XCTAssertEqual(v4Names.subtracting(v3Names), ["KitchenOwnershipRecord"])
    XCTAssertEqual(KitchenMemorySchemaV4.models.count, KitchenMemorySchemaV3.models.count + 1)
    let model = try XCTUnwrap(
      NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV4.models)
    )
    let entity = try XCTUnwrap(model.entitiesByName["KitchenOwnershipRecord"])
    XCTAssertEqual(Set(entity.attributesByName.keys), ["id", "kitchenID", "ownerID"])
    XCTAssertTrue(entity.relationshipsByName.isEmpty)
  }

  func testV5AddsTheFrozenRecipeAuthorityShape() throws {
    let v4Names = Set(KitchenMemorySchemaV4.models.map { String(describing: $0) })
    let v5Names = Set(KitchenMemorySchemaV5.models.map { String(describing: $0) })
    XCTAssertEqual(v5Names.subtracting(v4Names), [
      "RecipePruneRecord", "RecipeSaveRecord", "RecipeSelectionRecord",
    ])

    let model = try XCTUnwrap(
      NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV5.models)
    )
    let expectedFields: [String: Set<String>] = [
      "RecipeSaveRecord": [
        "id", "kitchenID", "recipeID", "revisionID", "savedAt",
        "ancestryFormatVersion", "parentRevisionIDsData",
        "payloadManifestFormatVersion", "payloadManifestData",
        "revisionFormatVersion", "revisionDigest",
      ],
      "RecipeSelectionRecord": [
        "id", "kitchenID", "recipeID", "selectedRevisionID", "selectedAt",
        "frontierFormatVersion", "observedSelectionIDsData",
      ],
      "RecipePruneRecord": [
        "id", "kitchenID", "recipeID", "prunedAt", "antiResurrectionUntil",
        "frontierFormatVersion", "frontierData", "frontierDigest",
      ],
      "RecipeDeletionRecord": ["id", "kitchenID", "recipeID", "deletedAt"],
      "RecipeDeletionResolutionRecord": [
        "id", "kitchenID", "recipeID", "deletionID", "restoredAt",
      ],
    ]
    for (name, fields) in expectedFields {
      let entity = try XCTUnwrap(model.entitiesByName[name])
      XCTAssertEqual(Set(entity.attributesByName.keys), fields, name)
      XCTAssertTrue(entity.relationshipsByName.isEmpty, name)
      XCTAssertTrue(entity.uniquenessConstraints.isEmpty, name)
    }
  }

  // Every assignment is part of the frozen persistence contract.
  // swiftlint:disable:next function_body_length
  func testV5RecipeAuthorityInitializersPreserveEveryFrozenField() throws {
    let kitchenID = try XCTUnwrap(
      UUID(uuidString: "00000000-0000-0000-0000-000000000001")
    )
    let recipeID = try XCTUnwrap(
      UUID(uuidString: "00000000-0000-0000-0000-000000000002")
    )
    let revisionID = try XCTUnwrap(
      UUID(uuidString: "00000000-0000-0000-0000-000000000003")
    )
    let operationID = try XCTUnwrap(
      UUID(uuidString: "00000000-0000-0000-0000-000000000004")
    )
    let timestamp = Date(timeIntervalSince1970: 123)
    let laterTimestamp = Date(timeIntervalSince1970: 456)
    let firstData = Data([1, 2, 3])
    let secondData = Data([4, 5, 6])
    let thirdData = Data([7, 8, 9])

    let save = RecipeSaveRecord(
      id: operationID,
      kitchenID: kitchenID,
      recipeID: recipeID,
      revisionID: revisionID,
      savedAt: timestamp,
      ancestryFormatVersion: 1,
      parentRevisionIDsData: firstData,
      payloadManifestFormatVersion: 2,
      payloadManifestData: secondData,
      revisionFormatVersion: 3,
      revisionDigest: thirdData
    )
    XCTAssertEqual(save.id, operationID)
    XCTAssertEqual(save.kitchenID, kitchenID)
    XCTAssertEqual(save.recipeID, recipeID)
    XCTAssertEqual(save.revisionID, revisionID)
    XCTAssertEqual(save.savedAt, timestamp)
    XCTAssertEqual(save.ancestryFormatVersion, 1)
    XCTAssertEqual(save.parentRevisionIDsData, firstData)
    XCTAssertEqual(save.payloadManifestFormatVersion, 2)
    XCTAssertEqual(save.payloadManifestData, secondData)
    XCTAssertEqual(save.revisionFormatVersion, 3)
    XCTAssertEqual(save.revisionDigest, thirdData)

    let selection = RecipeSelectionRecord(
      id: operationID,
      kitchenID: kitchenID,
      recipeID: recipeID,
      selectedRevisionID: revisionID,
      selectedAt: timestamp,
      frontierFormatVersion: 4,
      observedSelectionIDsData: firstData
    )
    XCTAssertEqual(selection.id, operationID)
    XCTAssertEqual(selection.kitchenID, kitchenID)
    XCTAssertEqual(selection.recipeID, recipeID)
    XCTAssertEqual(selection.selectedRevisionID, revisionID)
    XCTAssertEqual(selection.selectedAt, timestamp)
    XCTAssertEqual(selection.frontierFormatVersion, 4)
    XCTAssertEqual(selection.observedSelectionIDsData, firstData)

    let prune = RecipePruneRecord(
      id: operationID,
      kitchenID: kitchenID,
      recipeID: recipeID,
      prunedAt: timestamp,
      antiResurrectionUntil: laterTimestamp,
      frontierFormatVersion: 5,
      frontierData: secondData,
      frontierDigest: thirdData
    )
    XCTAssertEqual(prune.id, operationID)
    XCTAssertEqual(prune.kitchenID, kitchenID)
    XCTAssertEqual(prune.recipeID, recipeID)
    XCTAssertEqual(prune.prunedAt, timestamp)
    XCTAssertEqual(prune.antiResurrectionUntil, laterTimestamp)
    XCTAssertEqual(prune.frontierFormatVersion, 5)
    XCTAssertEqual(prune.frontierData, secondData)
    XCTAssertEqual(prune.frontierDigest, thirdData)
  }

  func testV3AddsExactlyTheFiveFrozenCookingSessionRecordFamilies() {
    let v2Names = Set(KitchenMemorySchemaV2.models.map { String(describing: $0) })
    let v3Names = Set(KitchenMemorySchemaV3.models.map { String(describing: $0) })

    XCTAssertEqual(
      v3Names.subtracting(v2Names),
      [
        "CookingSessionRecord",
        "SessionClosureRecord",
        "SessionDeletionRecord",
        "SessionDeletionResolutionRecord",
        "SessionFactRecord",
      ]
    )
    XCTAssertEqual(KitchenMemorySchemaV3.models.count, KitchenMemorySchemaV2.models.count + 5)
  }

  func testV3GeneratedSessionSchemaMatchesTheFrozenPhysicalContract() throws {
    let model = try XCTUnwrap(
      NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV3.models)
    )
    let expectedFields: [String: Set<String>] = [
      "CookingSessionRecord": [
        "id", "kitchenID", "recipeID", "recipeRevisionID", "startedAt",
        "snapshotFormatVersion", "snapshotData", "snapshotDigest",
        "sourceSessionID", "sourceClosureID",
      ],
      "SessionFactRecord": [
        "id", "sessionID", "kitchenID", "kind", "targetSnapshotElementID",
        "authoredAt", "causalHeadsFormatVersion", "causalHeadsData",
        "payloadFormatVersion", "payloadData", "payloadDigest",
      ],
      "SessionClosureRecord": [
        "id", "sessionID", "kitchenID", "finishedAt", "causalHeadsFormatVersion",
        "causalHeadsData", "snapshotFormatVersion", "snapshotDigest",
        "projectionFormatVersion", "projectionDigest", "outcomeFormatVersion",
        "outcomeData",
      ],
      "SessionDeletionRecord": [
        "id", "sessionID", "kitchenID", "deletedAt", "sessionHeadsFormatVersion",
        "sessionHeadsData", "dispositionHeadsFormatVersion", "dispositionHeadsData",
      ],
      "SessionDeletionResolutionRecord": [
        "id", "deletionID", "sessionID", "kitchenID", "restoredAt",
        "dispositionHeadsFormatVersion", "dispositionHeadsData",
      ],
    ]

    for (name, fields) in expectedFields {
      let entity = try XCTUnwrap(model.entitiesByName[name])
      XCTAssertEqual(Set(entity.attributesByName.keys), fields, name)
      XCTAssertTrue(entity.relationshipsByName.isEmpty, name)
      XCTAssertTrue(entity.uniquenessConstraints.isEmpty, name)
      XCTAssertTrue(entity.indexes.isEmpty, name)
      XCTAssertTrue(
        entity.attributesByName.values.allSatisfy {
          !$0.allowsExternalBinaryDataStorage
        },
        name
      )
    }
  }

  // Keeping the complete released manifest together makes field drift visible.
  // swiftlint:disable:next function_body_length
  func testGeneratedV1AndV2ModelIncludesDeclaredAlphaPayloadFields() throws {
    let model = try XCTUnwrap(
      NSManagedObjectModel.makeManagedObjectModel(for: KitchenMemorySchemaV2.models)
    )
    let expectedTypes: [String: [String: NSAttributeType]] = [
      "KitchenRecord": ["id": .UUIDAttributeType, "name": .stringAttributeType],
      "RecipeRecord": [
        "id": .UUIDAttributeType, "kitchenID": .UUIDAttributeType,
        "currentRevisionID": .UUIDAttributeType,
      ],
      "RecipeRevisionRecord": [
        "id": .UUIDAttributeType, "recipeID": .UUIDAttributeType,
        "revisionNumber": .integer64AttributeType, "title": .stringAttributeType,
        "summary": .stringAttributeType, "authorName": .stringAttributeType,
        "contentLanguage": .stringAttributeType, "sourceData": .binaryDataAttributeType,
        "componentsData": .binaryDataAttributeType,
        "claimsData": .binaryDataAttributeType, "yieldData": .binaryDataAttributeType,
        "prepSeconds": .integer64AttributeType,
        "cookSeconds": .integer64AttributeType, "totalSeconds": .integer64AttributeType,
        "cuisinesData": .binaryDataAttributeType, "categoriesData": .binaryDataAttributeType,
        "keywordsData": .binaryDataAttributeType,
        "componentMergeSourcesData": .binaryDataAttributeType,
      ],
      "RecipeMediaRecord": [
        "id": .UUIDAttributeType, "revisionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "role": .stringAttributeType,
        "assetName": .stringAttributeType, "mediaAccessibilityLabel": .stringAttributeType,
      ],
      "EquipmentRecord": [
        "id": .UUIDAttributeType, "revisionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "originalText": .stringAttributeType,
        "quantityData": .binaryDataAttributeType, "name": .stringAttributeType,
        "isOptional": .booleanAttributeType,
      ],
      "IngredientSectionRecord": [
        "id": .UUIDAttributeType, "revisionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "title": .stringAttributeType,
      ],
      "RecipeIngredientRecord": [
        "id": .UUIDAttributeType, "sectionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "originalText": .stringAttributeType,
        "presentationMode": .stringAttributeType, "customDisplayText": .stringAttributeType,
        "quantityData": .binaryDataAttributeType, "unitText": .stringAttributeType,
        "packageData": .binaryDataAttributeType, "ingredientText": .stringAttributeType,
        "preparation": .stringAttributeType, "note": .stringAttributeType,
        "isOptional": .booleanAttributeType, "scalingBehavior": .stringAttributeType,
        "parseState": .stringAttributeType, "alternativeData": .binaryDataAttributeType,
      ],
      "InstructionSectionRecord": [
        "id": .UUIDAttributeType, "revisionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "title": .stringAttributeType,
      ],
      "InstructionStepRecord": [
        "id": .UUIDAttributeType, "sectionID": .UUIDAttributeType,
        "sortIndex": .integer64AttributeType, "name": .stringAttributeType,
        "text": .stringAttributeType, "durationSeconds": .integer64AttributeType,
        "temperatureData": .binaryDataAttributeType,
      ],
      "RecipeDeletionRecord": [
        "id": .UUIDAttributeType, "recipeID": .UUIDAttributeType,
        "kitchenID": .UUIDAttributeType, "deletedAt": .dateAttributeType,
      ],
      "RecipeDeletionResolutionRecord": [
        "id": .UUIDAttributeType, "deletionID": .UUIDAttributeType,
        "recipeID": .UUIDAttributeType, "kitchenID": .UUIDAttributeType,
        "restoredAt": .dateAttributeType,
      ],
    ]
    let optionalFields: [String: Set<String>] = [
      "RecipeRevisionRecord": [
        "summary", "authorName", "contentLanguage", "sourceData", "claimsData", "yieldData", "componentsData",
        "prepSeconds", "cookSeconds", "totalSeconds", "componentMergeSourcesData",
      ],
      "RecipeMediaRecord": ["mediaAccessibilityLabel"],
      "EquipmentRecord": ["quantityData"],
      "IngredientSectionRecord": ["title"],
      "RecipeIngredientRecord": [
        "customDisplayText", "quantityData", "unitText", "packageData",
        "ingredientText", "preparation", "note", "alternativeData",
      ],
      "InstructionSectionRecord": ["title"],
      "InstructionStepRecord": ["name", "durationSeconds", "temperatureData"],
      "RecipeDeletionRecord": ["deletedAt"],
      "RecipeDeletionResolutionRecord": ["kitchenID", "restoredAt"],
    ]

    XCTAssertEqual(Set(model.entitiesByName.keys), Set(expectedTypes.keys))
    for (entityName, fields) in expectedTypes {
      let entity = try XCTUnwrap(model.entitiesByName[entityName])
      XCTAssertEqual(Set(entity.attributesByName.keys), Set(fields.keys), entityName)
      XCTAssertTrue(entity.relationshipsByName.isEmpty, entityName)
      for (fieldName, type) in fields {
        let attribute = try XCTUnwrap(entity.attributesByName[fieldName])
        XCTAssertEqual(attribute.attributeType, type, "\(entityName).\(fieldName)")
        XCTAssertEqual(
          attribute.isOptional,
          optionalFields[entityName, default: []].contains(fieldName),
          "\(entityName).\(fieldName)"
        )
      }
    }
    XCTAssertEqual(
      model.entitiesByName["RecipeMediaRecord"]?
        .attributesByName["mediaAccessibilityLabel"]?.renamingIdentifier,
      "accessibilityLabel"
    )
  }

  func testLocalConfigurationDisablesCloudKit() throws {
    let configuration = try KitchenMemorySchema.makeConfiguration(
      schema: Schema(versionedSchema: KitchenMemorySchemaV1.self),
      inMemory: true,
      storeURL: nil,
      synchronization: .localOnly
    )

    XCTAssertTrue(configuration.isStoredInMemoryOnly)
    XCTAssertNil(configuration.cloudKitContainerIdentifier)
  }

  func testPersonalCloudConfigurationUsesTheNamedPrivateContainer() throws {
    let configuration = try KitchenMemorySchema.makeConfiguration(
      schema: Schema(versionedSchema: KitchenMemorySchemaV1.self),
      inMemory: false,
      storeURL: nil,
      synchronization: .personalCloud(containerIdentifier: "iCloud.example.Kitchen")
    )

    XCTAssertFalse(configuration.isStoredInMemoryOnly)
    XCTAssertEqual(configuration.cloudKitContainerIdentifier, "iCloud.example.Kitchen")
  }

  func testLocalAndPersonalCloudConfigurationsUseTheSameDurableStore() throws {
    let schema = Schema(versionedSchema: KitchenMemorySchemaV2.self)
    let localConfiguration = try KitchenMemorySchema.makeConfiguration(
      schema: schema,
      inMemory: false,
      storeURL: nil,
      synchronization: .localOnly
    )
    let cloudConfiguration = try KitchenMemorySchema.makeConfiguration(
      schema: schema,
      inMemory: false,
      storeURL: nil,
      synchronization: .personalCloud(containerIdentifier: "iCloud.example.Kitchen")
    )

    XCTAssertEqual(localConfiguration.url, cloudConfiguration.url)
  }

  func testLocalOnlyChangesRemainInHistoryForFutureCloudReconnection() throws {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "KitchenMemoryCloudReconnectionHistoryTests")
      .appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appending(path: "KitchenMemory.store")

    do {
      let container = try KitchenMemorySchema.makeContainer(storeURL: storeURL)
      let repository = SwiftDataRecipeRepository(modelContainer: container)
      try repository.save(Kitchen(name: "Offline kitchen"))
    }

    let reopenedContainer = try KitchenMemorySchema.makeContainer(storeURL: storeURL)
    let history = try ModelContext(reopenedContainer).fetchHistory(
      HistoryDescriptor<DefaultHistoryTransaction>()
    )

    XCTAssertFalse(history.isEmpty)
  }

  func testPersonalCloudRejectsDisposableAndExplicitlyLocatedStores() throws {
    let schema = Schema(versionedSchema: KitchenMemorySchemaV1.self)
    let temporaryURL = FileManager.default.temporaryDirectory.appending(path: "Kitchen.store")

    XCTAssertThrowsError(try KitchenMemorySchema.makeConfiguration(
      schema: schema,
      inMemory: true,
      storeURL: nil,
      synchronization: .personalCloud(containerIdentifier: "iCloud.example.Kitchen")
    )) { error in
      XCTAssertEqual(
        error as? KitchenMemorySchemaError,
        .cloudRequiresDefaultStore
      )
    }
    XCTAssertThrowsError(try KitchenMemorySchema.makeConfiguration(
      schema: schema,
      inMemory: false,
      storeURL: temporaryURL,
      synchronization: .personalCloud(containerIdentifier: "iCloud.example.Kitchen")
    )) { error in
      XCTAssertEqual(
        error as? KitchenMemorySchemaError,
        .cloudRequiresDefaultStore
      )
    }
  }

  func testExplicitLocalStoreRetainsItsRequestedURL() throws {
    let storeURL = FileManager.default.temporaryDirectory.appending(path: "Explicit.store")
    let configuration = try KitchenMemorySchema.makeConfiguration(
      schema: Schema(versionedSchema: KitchenMemorySchemaV1.self),
      inMemory: false,
      storeURL: storeURL,
      synchronization: .localOnly
    )

    XCTAssertEqual(configuration.url, storeURL)
    XCTAssertNil(configuration.cloudKitContainerIdentifier)
  }

  func testReleasedV1StoreMigratesWithoutChangingRecipeContent() throws {
    let fixture = try MigrationFixtureStore.make(version: .releasedV1, title: "V1 Soup")
    defer { fixture.remove() }
    let migratedContainer = try KitchenMemorySchema.makeContainer(storeURL: fixture.storeURL)
    let repository = SwiftDataRecipeRepository(modelContainer: migratedContainer)
    let stored = try XCTUnwrap(
      repository.recipe(id: Recipe.ID(rawValue: fixture.recipeID))
    )

    XCTAssertEqual(migratedContainer.schema.version, Schema.Version(10, 0, 0))
    XCTAssertEqual(stored.revision.title, "V1 Soup")
    try assertFixtureGraph(repository, fixture: fixture, title: "V1 Soup")
    XCTAssertTrue(
      try ModelContext(migratedContainer)
        .fetch(FetchDescriptor<RecipeDeletionRecord>())
        .isEmpty
    )
  }

  func testReleasedV2StoreMigratesWithDeletionAndRestorationEvidenceIntact() throws {
    let fixture = try MigrationFixtureStore.make(version: .releasedV2, title: "V2 Soup")
    defer { fixture.remove() }
    let migratedContainer = try KitchenMemorySchema.makeContainer(storeURL: fixture.storeURL)
    let repository = SwiftDataRecipeRepository(modelContainer: migratedContainer)

    XCTAssertEqual(migratedContainer.schema.version, Schema.Version(10, 0, 0))
    XCTAssertEqual(
      try repository.recipe(id: Recipe.ID(rawValue: fixture.recipeID))?.revision.title,
      "V2 Soup"
    )
    try assertFixtureGraph(repository, fixture: fixture, title: "V2 Soup")
    let context = ModelContext(migratedContainer)
    XCTAssertEqual(try context.fetch(FetchDescriptor<RecipeDeletionRecord>()).map(\.id), [
      try XCTUnwrap(fixture.deletionID),
    ])
    XCTAssertEqual(
      try context.fetch(FetchDescriptor<RecipeDeletionResolutionRecord>()).map(\.id),
      [try XCTUnwrap(fixture.resolutionID)]
    )
    XCTAssertTrue(try context.fetch(FetchDescriptor<CookingSessionRecord>()).isEmpty)
  }

  func testReleasedV3StoreMigratesToV4WithoutInventingAnOwner() throws {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "KitchenMemoryV3ToV4Tests")
      .appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appending(path: "KitchenMemory.store")
    let kitchenID = UUID()
    do {
      let schema = Schema(versionedSchema: KitchenMemorySchemaV3.self)
      let configuration = ModelConfiguration(
        "KitchenMemory",
        schema: schema,
        url: storeURL,
        cloudKitDatabase: .none
      )
      let container = try ModelContainer(for: schema, configurations: [configuration])
      let context = ModelContext(container)
      context.insert(KitchenRecord(id: kitchenID, name: "V3 Kitchen"))
      try context.save()
    }

    let migrated = try KitchenMemorySchema.makeContainer(storeURL: storeURL)
    let repository = SwiftDataRecipeRepository(modelContainer: migrated)

    XCTAssertEqual(migrated.schema.version, Schema.Version(10, 0, 0))
    XCTAssertEqual(
      try repository.kitchen(id: Kitchen.ID(rawValue: kitchenID)),
      Kitchen(id: Kitchen.ID(rawValue: kitchenID), name: "V3 Kitchen")
    )
    XCTAssertTrue(
      try ModelContext(migrated).fetch(FetchDescriptor<KitchenOwnershipRecord>()).isEmpty
    )
  }

  func testInterruptedV2ToV3MigrationLeavesTheReleasedStoreRecoverable() throws {
    let fixture = try MigrationFixtureStore.make(version: .releasedV2, title: "Interrupted Soup")
    defer { fixture.remove() }
    let v3Schema = Schema(versionedSchema: KitchenMemorySchemaV3.self)
    let interruptedConfiguration = ModelConfiguration(
      "KitchenMemory",
      schema: v3Schema,
      url: fixture.storeURL,
      cloudKitDatabase: .none
    )

    XCTAssertThrowsError(try ModelContainer(
      for: v3Schema,
      migrationPlan: InterruptedV3MigrationPlan.self,
      configurations: [interruptedConfiguration]
    ))

    do {
      let v2Schema = Schema(versionedSchema: KitchenMemorySchemaV2.self)
      let configuration = ModelConfiguration(
        "KitchenMemory",
        schema: v2Schema,
        url: fixture.storeURL,
        cloudKitDatabase: .none
      )
      let releasedContainer = try ModelContainer(
        for: v2Schema,
        configurations: [configuration]
      )
      let revisions = try ModelContext(releasedContainer).fetch(
        FetchDescriptor<RecipeRevisionRecord>()
      )
      XCTAssertEqual(
        Set(revisions.map(\.title)),
        ["Interrupted Soup", "Original Interrupted Soup"]
      )
    }

    let migratedContainer = try KitchenMemorySchema.makeContainer(storeURL: fixture.storeURL)
    XCTAssertEqual(migratedContainer.schema.version, Schema.Version(10, 0, 0))
  }

  private func assertFixtureGraph(
    _ repository: SwiftDataRecipeRepository,
    fixture: MigrationFixtureStore,
    title: String
  ) throws {
    let stored = try XCTUnwrap(repository.recipe(id: Recipe.ID(rawValue: fixture.recipeID)))
    XCTAssertEqual(stored.revision.title, title)
    XCTAssertEqual(stored.revision.source?.canonicalURL?.absoluteString, "https://example.com/fixture-soup")
    XCTAssertEqual(stored.revision.sourceCapture?.payload, Data("{\"name\":\"Fixture Soup\"}".utf8))
    XCTAssertEqual(stored.revision.media.map(\.assetName), ["fixture-soup"])
    XCTAssertEqual(stored.revision.equipment.map(\.originalText), ["1 soup pot"])
    XCTAssertEqual(
      stored.revision.ingredientSections.flatMap(\.ingredients).map(\.originalText),
      ["1 onion, diced"]
    )
    XCTAssertEqual(
      stored.revision.instructionSections.flatMap(\.steps).map(\.text),
      ["Simmer gently."]
    )
    XCTAssertEqual(
      try repository.revisions(for: Recipe.ID(rawValue: fixture.recipeID)).map(\.id.rawValue),
      [fixture.revisionID, fixture.olderRevisionID]
    )
  }
}

private enum InjectedMigrationError: Error, Equatable {
  case interrupted
}

private enum InterruptedV3MigrationPlan: SchemaMigrationPlan {
  static var schemas: [any VersionedSchema.Type] {
    [KitchenMemorySchemaV2.self, KitchenMemorySchemaV3.self]
  }

  static var stages: [MigrationStage] {
    [
      .custom(
        fromVersion: KitchenMemorySchemaV2.self,
        toVersion: KitchenMemorySchemaV3.self,
        willMigrate: { _ in throw InjectedMigrationError.interrupted },
        didMigrate: nil
      ),
    ]
  }
}

// swiftlint:enable file_length
