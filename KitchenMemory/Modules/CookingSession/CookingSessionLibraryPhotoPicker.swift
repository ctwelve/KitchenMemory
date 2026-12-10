// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

#if os(iOS)
import Foundation
import KitchenKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CookingSessionLibraryPhotoPicker: UIViewControllerRepresentable {
  let complete: ([PHPickerResult]) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(complete: complete) }

  func makeUIViewController(context: Context) -> PHPickerViewController {
    var configuration = PHPickerConfiguration()
    configuration.filter = .images
    configuration.selection = .ordered
    configuration.selectionLimit = 0
    configuration.preferredAssetRepresentationMode = .current
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

  final class Coordinator: NSObject, PHPickerViewControllerDelegate {
    let complete: ([PHPickerResult]) -> Void
    init(complete: @escaping ([PHPickerResult]) -> Void) { self.complete = complete }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
      complete(results)
    }
  }

  static func prepare(_ results: [PHPickerResult]) async -> CookingSessionPhotoSelection {
    var inputs: [SessionPhotoInput] = []
    for result in results {
      if let input = try? await loadPhoto(result.itemProvider) { inputs.append(input) }
    }
    return .init(inputs: inputs, failed: results.count - inputs.count)
  }

  /// The provider owns the temporary file only for this callback.
  private static func loadPhoto(_ provider: NSItemProvider) async throws -> SessionPhotoInput {
    try await withCheckedThrowingContinuation { continuation in
      _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
        continuation.resume(with: Result {
          guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
          return try SessionPhotoInput(jpeg: RecipePrivateImage.importedData(from: url))
        })
      }
    }
  }
}
#endif
