// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreTransferable
import Foundation
import KitchenKit
import SwiftUI
import UniformTypeIdentifiers

extension RecipeLibraryModel {
  /// A delayed system request must still belong to the selected Recipe and the same owner.
  func exportRecipe(_ selected: StoredRecipe) async throws -> Data {
    guard let epoch = authoringOwnerEpoch(), selectedRecipe?.revision.id == selected.revision.id,
          selectedRecipeID == selected.id, try exportOwnerMatches() else {
      throw CocoaError(.fileReadNoPermission)
    }
    let revision = try library.recipeForExport(id: selected.id, revisionID: selected.revision.id)
    let bytes = try await RecipeArchive.zip(revision)
    guard authoringOwnerEpoch() == epoch, selectedRecipeID == selected.id,
          selectedRecipe?.revision.id == revision.id, try exportOwnerMatches() else {
      throw CocoaError(.fileReadNoPermission)
    }
    _ = try library.recipeForExport(id: selected.id, revisionID: revision.id)
    return bytes
  }
}

struct RecipeExportButton: View {
  let model: RecipeLibraryModel
  let recipe: StoredRecipe
  @State private var request: Request?
  @State private var presenting = false
  @State private var failed = false

  var body: some View {
    Button(.recipeExportAction, systemImage: "square.and.arrow.up") {
      guard let owner = model.authoringOwnerEpoch() else {
        failed = true
        return
      }
      request = Request { [model, recipe] in
        guard model.authoringOwnerEpoch() == owner else { throw CocoaError(.fileReadNoPermission) }
        return try await model.exportRecipe(recipe)
      }
      presenting = true
    }
    .fileExporter(isPresented: $presenting, item: request, contentTypes: [.zip], defaultFilename: "Recipe") { result in
      request = nil
      if case .failure = result { failed = true }
    } onCancellation: {
      request = nil
    }
    .alert(.recipeExportFailure, isPresented: $failed) {}
  }

  private nonisolated struct Request: Transferable {
    let prepare: @MainActor @Sendable () async throws -> Data

    static var transferRepresentation: some TransferRepresentation {
      DataRepresentation(exportedContentType: .zip) { request in try await request.prepare() }
    }
  }
}
