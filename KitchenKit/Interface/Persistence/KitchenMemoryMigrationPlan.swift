// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import SwiftData

/// The immutable schema shipped by Kitchen Memory 0.1.0.
///
/// Published local and CloudKit names remain frozen. Every later change adds a
/// new schema and migration stage rather than editing this definition.
public enum KitchenMemorySchemaV1: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(1, 0, 0)

  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = [
    KitchenRecord.self,
    RecipeRecord.self,
    RecipeRevisionRecord.self,
    RecipeMediaRecord.self,
    EquipmentRecord.self,
    IngredientSectionRecord.self,
    RecipeIngredientRecord.self,
    InstructionSectionRecord.self,
    InstructionStepRecord.self,
  ]
}

/// Adds durable recipe-deletion intent and observed restoration records.
///
/// V1's recipe graph remains byte-for-byte compatible. The two new additive
/// record types let every repository read converge after disconnected devices
/// exchange edits and deletions without changing Domain values.
public enum KitchenMemorySchemaV2: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(2, 0, 0)

  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = [
    KitchenRecord.self,
    RecipeRecord.self,
    RecipeDeletionRecord.self,
    RecipeDeletionResolutionRecord.self,
    RecipeRevisionRecord.self,
    RecipeMediaRecord.self,
    EquipmentRecord.self,
    IngredientSectionRecord.self,
    RecipeIngredientRecord.self,
    InstructionSectionRecord.self,
    InstructionStepRecord.self,
  ]
}

/// Adds immutable Cooking Session document evidence without changing V2 rows.
public enum KitchenMemorySchemaV3: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(3, 0, 0)

  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV2.models + [
    CookingSessionRecord.self,
    SessionFactRecord.self,
    SessionClosureRecord.self,
    SessionDeletionRecord.self,
    SessionDeletionResolutionRecord.self,
  ]
}

/// Adds explicit account-scoped Kitchen ownership without rewriting V1 rows.
public enum KitchenMemorySchemaV4: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(4, 0, 0)

  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV3.models + [
    KitchenOwnershipRecord.self,
  ]
}

/// Adds immutable Recipe authority evidence and disposition chronology.
public enum KitchenMemorySchemaV5: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(5, 0, 0)

  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV4.models + [
    RecipeSaveRecord.self,
    RecipeSelectionRecord.self,
    RecipePruneRecord.self,
  ]
}

/// Adds private image payloads without changing published Recipe rows.
public enum KitchenMemorySchemaV6: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(6, 0, 0)
  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV5.models + [
    RecipeImagePayloadRecord.self,
  ]
}

/// Adds shared organization actions and reconstructive checkpoints without changing V6 rows.
public enum KitchenMemorySchemaV7: VersionedSchema {
  /// Version used by SwiftData to recognize this historical schema generation.
  public static let versionIdentifier = Schema.Version(7, 0, 0)
  /// Complete model membership for this generation; historical model declarations remain frozen.
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV6.models + [
    OrganizationActionRecord.self,
    OrganizationCheckpointRecord.self,
  ]
}

/// Adds scalar, immutable Planned Cook evidence without changing V7 rows.
public enum KitchenMemorySchemaV8: VersionedSchema {
  public static let versionIdentifier = Schema.Version(8, 0, 0)
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV7.models + [
    PlannedCookEvidenceRecord.self,
  ]
}

/// Adds synchronized Smart Folder definitions without changing Recipe ownership.
public enum KitchenMemorySchemaV9: VersionedSchema {
  public static let versionIdentifier = Schema.Version(9, 0, 0)
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV8.models + [SmartFolderEvidenceRecord.self]
}

/// The ordered migration path for Kitchen Memory's private local store.
///
/// Session photo bytes synchronize separately from their logical attachment Facts.
public enum KitchenMemorySchemaV10: VersionedSchema {
  public static let versionIdentifier = Schema.Version(10, 0, 0)
  public static let models: [any PersistentModel.Type] = KitchenMemorySchemaV9.models + [SessionPhotoPayloadRecord.self]
}

/// Declares adjacent additive lightweight stages through V10 while preserving
/// historical record names and meanings. This local plan does not administer
/// CloudKit schema deployment or promise migration of every historical alpha store.
public enum KitchenMemoryMigrationPlan: SchemaMigrationPlan {
  /// Historical schema sequence accepted by the local migration plan, from V1 through V10.
  public static let schemas: [any VersionedSchema.Type] = [
    KitchenMemorySchemaV1.self,
    KitchenMemorySchemaV2.self,
    KitchenMemorySchemaV3.self,
    KitchenMemorySchemaV4.self,
    KitchenMemorySchemaV5.self,
    KitchenMemorySchemaV6.self,
    KitchenMemorySchemaV7.self,
    KitchenMemorySchemaV8.self,
    KitchenMemorySchemaV9.self,
    KitchenMemorySchemaV10.self,
  ]

  /// Adjacent additive lightweight migrations; schema membership alone does not prove
  /// arbitrary alpha-store compatibility.
  public static let stages: [MigrationStage] = [
    .lightweight(fromVersion: KitchenMemorySchemaV1.self, toVersion: KitchenMemorySchemaV2.self),
    .lightweight(fromVersion: KitchenMemorySchemaV2.self, toVersion: KitchenMemorySchemaV3.self),
    .lightweight(fromVersion: KitchenMemorySchemaV3.self, toVersion: KitchenMemorySchemaV4.self),
    .lightweight(fromVersion: KitchenMemorySchemaV4.self, toVersion: KitchenMemorySchemaV5.self),
    .lightweight(fromVersion: KitchenMemorySchemaV5.self, toVersion: KitchenMemorySchemaV6.self),
    .lightweight(fromVersion: KitchenMemorySchemaV6.self, toVersion: KitchenMemorySchemaV7.self),
    .lightweight(fromVersion: KitchenMemorySchemaV7.self, toVersion: KitchenMemorySchemaV8.self),
    .lightweight(fromVersion: KitchenMemorySchemaV8.self, toVersion: KitchenMemorySchemaV9.self),
    .lightweight(fromVersion: KitchenMemorySchemaV9.self, toVersion: KitchenMemorySchemaV10.self),
  ]
}
