// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Darwin
import Foundation
import KitchenKit

@main
struct LoadProbe {
  private enum Mode: String {
    case seed, baseline, trial
  }

  @MainActor static func main() throws {
    let arguments = CommandLine.arguments
    guard arguments.count >= 3, let mode = Mode(rawValue: arguments[1]) else {
      FileHandle.standardError.write(Data("Usage: load-probe seed|baseline|trial <disposable.sqlite>\n".utf8))
      exit(64)
    }
    let store = URL(fileURLWithPath: arguments[2])
    let exists = FileManager.default.fileExists(atPath: store.path)
    if mode == .seed, exists { throw CocoaError(.fileWriteFileExists) }
    if mode != .seed, !exists { throw CocoaError(.fileReadNoSuchFile) }
    let kitchen = Kitchen(id: .init(rawValue: UUID(uuidString: "D66A7208-262C-4081-BC0C-93E8D37B2FF5")!),
                          name: "Load probe")
    let repository = CoreDataRecipeRepository(modelContainer: try KitchenMemorySchema.makeContainer(storeURL: store))
    let samples = SampleFixture()
    let library = RecipeLibrary(kitchenID: kitchen.id, repository: repository, samples: samples,
                                importer: EmptyImports(), sampleFolderName: "Samples", sampleTagName: "samples")
    if mode == .seed {
      try repository.save(kitchen)
      let editor = RecipeEditor(repository: repository)
      for index in 0..<320 {
        var draft = RecipeDraft(
          title: "Recipe \(index)",
          summary: "A recipe from the load fixture.",
          ingredientLines: (1...10).map { "\($0) g ingredient \($0)" },
          instructionLines: (1...6).map { "Prepare ingredient \($0), then mix well." }
        )
        draft.equipment = [EquipmentItem(originalText: "mixing bowl", name: "bowl")]
        if index.isMultiple(of: 8) {
          draft.media = [RecipeMedia(role: .hero, imageData: Data(repeating: UInt8(truncatingIfNeeded: index),
                                                                 count: 1_048_576))]
        } else if index.isMultiple(of: 4) {
          draft.media = [RecipeMedia(role: .hero, assetName: "sample.soup")]
        }
        let first = try library.prepareSave(from: draft, original: nil, observedSelectionIDs: [])
        try library.save(first)
        if index.isMultiple(of: 16) {
          try library.delete(RecipeDeleteCommand(kitchenID: kitchen.id, recipeID: first.recipe.id))
        } else if index.isMultiple(of: 5) || index % 16 == 1 {
          let original = StoredRecipe(recipe: first.recipe, revision: first.revision)
          draft.title += " revised"
          if index.isMultiple(of: 8) {
            draft.media = [RecipeMedia(role: .hero, imageData: Data(repeating: UInt8(truncatingIfNeeded: index + 1),
                                                                   count: 1_048_576))]
          }
          let left = try library.prepareSave(from: draft, original: original, observedSelectionIDs: [first.selection.id])
          try library.save(left)
          if index % 16 == 1 {
            draft.title += " again"
            let right = try library.prepareSave(from: draft, original: original,
                                                observedSelectionIDs: [first.selection.id])
            try library.save(right)
          } else if index % 10 == 5 {
            draft.title += " again"
            _ = try editor.revise(recipeID: first.recipe.id, from: draft)
          }
        }
      }
      return
    }

    FileHandle.standardError.write(Data("BEGIN LOAD\n".utf8))
    let start = ContinuousClock.now
    let result: RecipeLibraryContents
    if mode == .baseline {
      let visible = try repository.recipes(in: kitchen.id)
      let installer = SampleRecipeInstallService(repository: repository, samples: samples)
      let presence = (try? installer.presence(in: kitchen.id, installedRecipeIDs: Set(visible.map(\.id)))) ?? .unavailable
      result = RecipeLibraryContents(
        recipes: visible, samplePresence: presence,
        reconciliations: try repository.reconciliations(in: kitchen.id),
        deletedRecipes: try repository.deletedRecipes(in: kitchen.id),
        recoveryRecipes: try repository.recoveryRecipes(in: kitchen.id)
      )
    } else {
      result = try library.load()
    }
    let elapsed = start.duration(to: .now).components
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    FileHandle.standardError.write(Data("END LOAD\n".utf8))
    let value = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
    let counts = [result.recipes.count, result.reconciliations.count, result.deletedRecipes.count,
                  result.recoveryRecipes.count].map(String.init).joined(separator: " ")
    print("\(mode.rawValue) \(value) \(usage.ru_maxrss) \(counts)")
  }
}

private struct SampleFixture: SampleRecipeProviding {
  func recipes(in kitchenID: Kitchen.ID) -> [StoredRecipe] { [] }
}

private struct EmptyImports: RecipeImportServing {
  func importRecipe(from url: URL) async throws -> [RecipeImportOption] { [] }
}
