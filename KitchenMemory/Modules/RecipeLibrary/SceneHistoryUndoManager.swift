// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

/// A retained native client must respect a newly opened editor, including when
/// the opposite direction still targets an independently eligible command.
/// The attached UndoKit manager always owns reservation and delivery.
@MainActor
final class SceneHistoryUndoManager: UndoManager {
  weak var presentation: OrganizationHistoryPresentation?

  private var attached: UndoManager? { presentation?.attachedManager }
  override var canUndo: Bool { presentation?.canUndo == true && attached?.canUndo == true }
  override var canRedo: Bool { presentation?.canRedo == true && attached?.canRedo == true }
  override var undoActionName: String { canUndo ? attached?.undoActionName ?? "" : "" }
  override var redoActionName: String { canRedo ? attached?.redoActionName ?? "" : "" }

  override func undo() {
    presentation?.refreshAvailability()
    if canUndo { attached?.undo() }
  }

  override func redo() {
    presentation?.refreshAvailability()
    if canRedo { attached?.redo() }
  }
}
