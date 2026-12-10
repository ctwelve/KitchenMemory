// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// A portable copy of one Revision. Keep this allowlist independent of the storage codec.
/// The system creates a standard ZIP when coordinating a directory for upload. No network is used.
nonisolated enum RecipeArchive {
  @concurrent static func zip(
    _ revision: RecipeRevision, didStage: @Sendable (URL) throws -> Void = { _ in }
  ) async throws -> Data {
    try Task.checkCancellation()
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? files.removeItem(at: root) }
    let folder = root.appendingPathComponent("Recipe", isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    let attachments = try revision.media.map { try Attachment($0, in: folder) }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try encoder.encode(Manifest(revision, media: attachments)).write(to: folder.appendingPathComponent("recipe.json"))
    try didStage(folder)
    try Task.checkCancellation()

    var archive: Result<Data, Error>?
    var error: NSError?
    NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &error) { url in
      archive = Result { try Data(contentsOf: url) }
    }
    if let error { throw error }
    guard let archive else { throw CocoaError(.fileWriteUnknown) }
    try Task.checkCancellation()
    return try archive.get()
  }

  private struct Attachment: Encodable {
    let id: RecipeMedia.ID
    let role: RecipeMedia.Role
    let description: String?
    let file: String?
    let omission: String?

    init(_ media: RecipeMedia, in directory: URL) throws {
      try Task.checkCancellation()
      id = media.id
      role = media.role
      description = media.accessibilityLabel
      guard media.isPrivateImage, let data = media.imageData else {
        file = nil
        omission = media.isPrivateImage ? "missing" : "bundledAsset"
        return
      }
      guard media.acceptsImageData(data), let jpeg = try? PrivatePhotoProcessing.normalizedJPEG(data) else {
        file = nil
        omission = "invalid"
        return
      }
      let name = id.rawValue.uuidString + ".jpg"
      try jpeg.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
      file = name
      omission = nil
    }
  }

  private struct Attribution: Encodable {
    let kind: RecipeSource.Kind
    let title: String?
    let authorName: String?
    let publisherName: String?

    init(_ source: RecipeSource) {
      kind = source.kind
      title = source.title
      authorName = source.authorName
      publisherName = source.publisherName
    }
  }

  private struct Claim: Encodable {
    let id: UUID
    let kind: RecipeClaim.Kind
    let wording: String
    let basis: String?
    let sourceField: String?
    let suppliedBy: Attribution?
    let correctedByCook: Bool
    let cook: String?
    let needsReview: Bool
    let wasReaffirmed: Bool

    init(_ claim: RecipeClaim, context: RecipeClaimReviewContext?) {
      id = claim.id
      kind = claim.kind
      wording = claim.wording
      basis = claim.basis
      sourceField = claim.sourceField
      needsReview = claim.needsReview(in: context)
      wasReaffirmed = claim.wasReaffirmed
      switch claim.attribution {
      case .supplied(let source):
        suppliedBy = Attribution(source)
        correctedByCook = false
        cook = nil
      case .cook(let author):
        suppliedBy = nil
        correctedByCook = true
        cook = author
      }
    }
  }

  private struct Manifest: Encodable {
    let version = 1
    let scope = "selectedRecipeRevision"
    let omitted = [
      "sourceURLs", "sourceCapture", "sessionHistory", "organization", "workingState",
      "otherRevisions", "componentContents", "componentMergeEvidence", "originalImageMetadata",
    ]
    let recipeID: Recipe.ID
    let revisionID: RecipeRevision.ID
    let revisionNumber: Int
    let title: String
    let summary: String?
    let authorName: String?
    let contentLanguage: RecipeContentLanguage?
    let attribution: Attribution?
    let recipeYield: RecipeYield?
    let prepDuration: RecipeDuration?
    let cookDuration: RecipeDuration?
    let totalDuration: RecipeDuration?
    let cuisines: [String]
    let categories: [String]
    let keywords: [String]
    let equipment: [EquipmentItem]
    let ingredientSections: [IngredientSection]
    let instructionSections: [InstructionSection]
    let components: [RecipeComponentLink]
    let claims: [Claim]
    let media: [Attachment]

    init(_ revision: RecipeRevision, media: [Attachment]) {
      recipeID = revision.recipeID
      revisionID = revision.id
      revisionNumber = revision.revisionNumber
      title = revision.title
      summary = revision.summary
      authorName = revision.authorName
      contentLanguage = revision.contentLanguage
      attribution = revision.source.map(Attribution.init)
      recipeYield = revision.recipeYield
      prepDuration = revision.prepDuration
      cookDuration = revision.cookDuration
      totalDuration = revision.totalDuration
      cuisines = revision.cuisines
      categories = revision.categories
      keywords = revision.keywords
      equipment = revision.equipment
      ingredientSections = revision.ingredientSections
      instructionSections = revision.instructionSections
      components = revision.components
      let context = revision.claimReviewContext
      claims = (revision.attributedClaims ?? []).map { Claim($0, context: context) }
      self.media = media
    }
  }
}
