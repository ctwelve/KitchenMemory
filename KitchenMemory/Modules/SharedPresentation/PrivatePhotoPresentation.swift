// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import ImageIO
import SwiftUI

/// Decodes private photo bytes after the caller resolves and verifies them.
enum PrivatePhotoPresentation {
  static func image(verifiedBytes: Data?, accessibilityLabel: String? = nil) -> Image? {
    guard let verifiedBytes,
          let source = CGImageSourceCreateWithData(verifiedBytes as CFData, nil),
          let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    return Image(decoded, scale: 1, label: Text(accessibilityLabel ?? ""))
  }
}
