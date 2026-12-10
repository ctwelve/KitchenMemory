// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Resolves Recipe images and prepares explicitly selected image files.
enum RecipePrivateImage {
  nonisolated static let maximumInputBytes = PrivatePhotoProcessing.maximumInputBytes

  nonisolated static func importedData(from url: URL) throws -> Data {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard size > 0, size <= maximumInputBytes else { throw CocoaError(.fileReadTooLarge) }
    return try normalized(Data(contentsOf: url))
  }

  nonisolated static func normalized(_ data: Data) throws -> Data {
    try PrivatePhotoProcessing.normalizedJPEG(data)
  }

  static func image(for media: RecipeMedia) -> Image? {
    if media.isPrivateImage {
      guard let data = media.imageData, media.acceptsImageData(data) else { return nil }
      return PrivatePhotoPresentation.image(verifiedBytes: data, accessibilityLabel: media.accessibilityLabel)
    }
#if os(macOS)
    guard let image = SampleRecipeCatalog.resourceBundle.image(forResource: media.assetName) else { return nil }
    return Image(nsImage: image)
#else
    guard let image = UIImage(named: media.assetName, in: SampleRecipeCatalog.resourceBundle, compatibleWith: nil)
    else { return nil }
    return Image(uiImage: image)
#endif
  }
}
