// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Synchronization

@main
struct Probe {
  static func main() async throws {
    let source = URL(fileURLWithPath: "/private/secret-location/fixture.json")
    let json = """
      {"@type":"Recipe","name":"Crème brûlée 🥄","author":"A. Cook",
       "recipeIngredient":["une pincée de sel"],"recipeInstructions":["Mélanger."],
       "suitableForDiet":"Vegetarian","privateNote":"never-export-source-payload"}
      """
    let options = try RecipeImportService.documentOptions(from: Data(json.utf8), sourceURL: source, format: .jsonLD)
    let draft = options[0].draft
    let pin = RecipeComponentLink(recipeID: .init(), revisionID: .init(),
      quantity: .init(originalText: "as needed"))
    let input = URL(fileURLWithPath: CommandLine.arguments[1])
    let image = try PrivatePhotoProcessing.normalizedJPEG(Data(contentsOf: input))
    let photo = RecipeMedia(role: .hero, imageData: image, accessibilityLabel: "Caramel")
    var missing = RecipeMedia(role: .gallery, imageData: image)
    missing.imageData = nil
    var invalid = RecipeMedia(role: .thumbnail, imageData: image)
    invalid.imageData = Data([0])
    let revision = RecipeRevision(recipeID: .init(), revisionNumber: 3, title: draft.title,
      authorName: draft.authorName, source: draft.source, sourceCapture: draft.sourceCapture,
      attributedClaims: draft.attributedClaims, media: [photo, missing, invalid],
      ingredientSections: draft.ingredientSections, instructionSections: draft.instructionSections,
      components: [pin])
    let bytes = try await RecipeArchive.zip(revision)
    let output = URL(fileURLWithPath: CommandLine.arguments[2])
    try bytes.write(to: output)
    print(revision.recipeID.rawValue, revision.id.rawValue, pin.recipeID.rawValue, pin.revisionID.rawValue)
    let original = revision
    try await verifyCancellation(of: revision, photo: photo)
    guard revision == original, try Data(contentsOf: output) == bytes else { throw CocoaError(.fileWriteUnknown) }
  }

  private static func verifyCancellation(of revision: RecipeRevision, photo: RecipeMedia) async throws {
    let stagedRoot = Mutex<URL?>(nil)
    let interrupted = Task {
      try await RecipeArchive.zip(revision) { folder in
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        guard files.contains("recipe.json"), files.contains(photo.id.rawValue.uuidString + ".jpg") else {
          throw CocoaError(.fileReadNoSuchFile)
        }
        stagedRoot.withLock { $0 = folder.deletingLastPathComponent() }
        withUnsafeCurrentTask { $0?.cancel() }
      }
    }
    try await requireCancellation(interrupted)
    guard let root = stagedRoot.withLock({ $0 }), !FileManager.default.fileExists(atPath: root.path) else {
      throw CocoaError(.fileWriteUnknown)
    }
    let cancelled = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await RecipeArchive.zip(revision)
    }
    try await requireCancellation(cancelled)
  }

  private static func requireCancellation(_ task: Task<Data, Error>) async throws {
    do {
      _ = try await task.value
      throw CocoaError(.fileWriteUnknown)
    } catch is CancellationError {}
  }
}
