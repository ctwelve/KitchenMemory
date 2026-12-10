// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

/// Destination policy for an automatic first Save, resolved from local Folder evidence.
public enum RecipeImportDestination: Equatable, Sendable {
  case unfiled
  case folder(Folder.ID)
  case suggestedFolder(String)
}

/// The placement retained with the exact automatic Save.
public enum RecipeImportPlacement: Codable, Equatable, Sendable {
  case unfiled
  case folder(Folder.ID)
  case destinationUnavailable
}

/// A device-local import admission receipt. Candidate contents remain in their own drafts.
public struct RecipeImportDelivery: Codable, Equatable, Sendable {
  /// An external request could not safely be looked up, staged, or published.
  public enum Failure: Error, Equatable, Sendable {
    /// Local receipt or draft evidence could not be read or saved.
    case storageUnavailable
    /// This identity is already bound to a different request.
    case conflictingRequest
    /// Automatic publication failed; the candidate or exact frozen Save remains recoverable.
    case publicationFailed
  }

  /// The identity supplied by the caller, not derived from the page or its contents.
  public let id: UUID
  let fingerprint: String
  /// Local recoverable candidate identities. The receipt survives independent candidate disposal.
  public let draftIDs: [UUID]
  /// The precise first-Save target, retained before publication.
  public internal(set) var recipeID: Recipe.ID?
  /// Placement is decided with the frozen Save, not recomputed during an exact retry.
  public internal(set) var placement: RecipeImportPlacement?
  /// Lets a successful replay bind the initially suggested Folder to its actual identity.
  public internal(set) var usedSuggestedFolder: Bool?
}
