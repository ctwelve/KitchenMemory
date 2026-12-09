// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

#if os(iOS)
import CoreTransferable
import Foundation
import KitchenKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CookingSessionLibraryPhotoPicker: View {
  let disabled: Bool
  let begin: () -> UUID?
  let complete: (UUID, [SessionPhotoInput], Int) -> Void
  @State private var selectedItems: [PhotosPickerItem] = []

  var body: some View {
    PhotosPicker(selection: $selectedItems, selectionBehavior: .ordered, matching: .images,
                 preferredItemEncoding: .current) {
      Label(.sessionPhotosLibrary, systemImage: "photo.on.rectangle")
    }
    .disabled(disabled)
    .onChange(of: selectedItems) { _, items in
      guard !items.isEmpty else { return }
      selectedItems = []
      guard let token = begin() else { return }
      let receiver = complete
      Task {
        var prepared: [SessionPhotoInput] = []
        for item in items {
          if let photo = try? await item.loadTransferable(type: PreparedSessionLibraryPhoto.self) {
            prepared.append(photo.input)
          }
        }
        receiver(token, prepared, items.count - prepared.count)
      }
    }
  }
}

/// Access expires with the system's transfer callback. Keep only the prepared JPEG.
private nonisolated struct PreparedSessionLibraryPhoto: Transferable {
  let input: SessionPhotoInput

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .image) { received in
      Self(input: try SessionPhotoInput(jpeg: RecipePrivateImage.importedData(from: received.file)))
    }
  }
}
#endif
