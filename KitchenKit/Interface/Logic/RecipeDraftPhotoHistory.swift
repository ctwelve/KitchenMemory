// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import UndoKit

/// One accepted photo pick or deliberate local photo edit. Picker bytes are already processed.
public enum RecipeDraftPhotoCommand: Sendable {
  case replaceHero(Data)
  case removeHero
  case addGallery([Data])
  case removeGallery(RecipeMedia.ID)
  // swiftlint:disable:next identifier_name
  case moveGallery(RecipeMedia.ID, by: Int)
}

/// A blocked removal or replacement. The original remains in place unless explicitly confirmed.
public struct RecipeDraftPhotoFallback: Identifiable, Sendable {
  public let id: UUID
  public var isReplacement: Bool { replacement != nil }
  let draftID: UUID
  let original: RecipeMedia
  let replacement: RecipeMedia?
}

public enum RecipeDraftPhotoResult: Sendable {
  case accepted
  case unchanged
  case retentionFailed
  case needsConfirmation(RecipeDraftPhotoFallback)
}

extension RecipeOrganizationHistory {
  /// Reclaims copies for an explicitly retired scene after its history has closed.
  /// The owner must first persist disposal or generation retirement. This does
  /// not touch the scene database, another scene, live drafts, or saved Recipes.
  public static func removeRetiredDraftMedia(at sceneDirectory: URL) throws {
    let objects = RecipeDraftPhotoStore.objects(in: sceneDirectory)
    if FileManager.default.fileExists(atPath: objects.path) {
      try FileManager.default.removeItem(at: objects)
    }
  }

  /// Records one photo edit in this logical window's ordered history.
  public func editDraftPhoto(_ draftID: UUID, command: RecipeDraftPhotoCommand) async throws -> RecipeDraftPhotoResult {
    guard let session, let host, let draftHost, let draftOperation else {
      throw RecipeOrganizationHistoryError.notOpen
    }
    _ = try await invalidateInterference()
    guard host.pending == nil, host.activeSave == nil, !sessionDeliveryIsBlocked else {
      throw RecipeOrganizationHistoryError.ineligible
    }
    return try await draftHost.editPhoto(draftID, command: command, in: session, operation: draftOperation)
  }

  /// Applies the exact confirmation if the original is still the same authored image.
  @discardableResult
  public func confirmDraftPhoto(_ fallback: RecipeDraftPhotoFallback) -> Bool {
    guard host?.pending == nil, host?.activeSave == nil, !sessionDeliveryIsBlocked else { return false }
    return draftHost?.confirmPhoto(fallback, in: session) ?? false
  }
}
