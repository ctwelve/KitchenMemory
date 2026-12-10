// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import ImageIO
import KitchenKit
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Native decoding and bounded, metadata-free storage of explicitly selected images.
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
      guard let data = media.imageData, media.acceptsImageData(data),
        let source = CGImageSourceCreateWithData(data as CFData, nil),
        let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
      return Image(decoded, scale: 1, label: Text(media.accessibilityLabel ?? ""))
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
