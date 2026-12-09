// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// A scene's history can outlive its window. Reclaim media only after durable retirement.
@MainActor
enum RetiredDraftMedia {
  static func sceneDirectories(in directory: URL) -> [URL] {
    let children = try? FileManager.default.contentsOfDirectory(at: directory,
      includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
    return (children ?? []).filter {
      UUID(uuidString: $0.lastPathComponent) != nil
        && (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }
  }

  static func reclaim(in scenes: [URL]) {
    scenes.forEach { try? RecipeOrganizationHistory.removeRetiredDraftMedia(at: $0) }
  }

  /// A new process can retry reclamation that was interrupted after durable retirement.
  static func cleanup(in directory: URL, activeGeneration: UUID) {
    for generationURL in sceneDirectories(in: directory) {
      for scene in sceneDirectories(in: generationURL) {
        let disposed = directory.appendingPathComponent(scene.lastPathComponent + ".disposed")
        if generationURL.lastPathComponent != activeGeneration.uuidString
          || FileManager.default.fileExists(atPath: disposed.path) {
          try? RecipeOrganizationHistory.removeRetiredDraftMedia(at: scene)
        }
      }
    }
  }
}
