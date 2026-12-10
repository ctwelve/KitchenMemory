// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit

/// Retains only what the inline editor changed. Untouched fields follow the
/// accepted Entry when app history updates it while Edit is open.
struct CookingSessionInlineEntryEdit {
  private struct TargetChange {
    let value: SessionProgressTarget?
  }

  let entryID: SessionEntry.ID
  private let editorID = UUID()
  private var changedText: String?
  private var changedTarget: TargetChange?
  private var pendingSaveID: UUID?

  init(entryID: SessionEntry.ID) {
    self.entryID = entryID
  }

  var hasChanges: Bool { changedText != nil || changedTarget != nil }

  func displayed(over current: SessionEntry) -> SessionEntry {
    SessionEntry(id: entryID, target: changedTarget.map(\.value) ?? current.target, text: changedText ?? current.text)
  }

  mutating func updateText(_ text: String, comparedTo current: SessionEntry) {
    changedText = pendingSaveID == nil && text.utf8.elementsEqual(current.text.utf8) ? nil : text
  }

  mutating func updateTarget(_ target: SessionProgressTarget?, comparedTo current: SessionEntry) {
    changedTarget = pendingSaveID == nil && target == current.target ? nil : TargetChange(value: target)
  }

  mutating func beginSave() -> Self {
    pendingSaveID = UUID()
    return self
  }

  /// Returns whether the accepted submission still represents every edit in this editor.
  mutating func completeSave(of submitted: Self, accepted: Bool) -> Bool {
    guard editorID == submitted.editorID, let pendingSaveID, pendingSaveID == submitted.pendingSaveID else {
      return false
    }
    self.pendingSaveID = nil
    return accepted && isSameDraft(as: submitted)
  }

  /// An accepted Save only closes the same editor if no newer edit replaced it.
  private func isSameDraft(as other: Self) -> Bool {
    editorID == other.editorID && changedText.map { Array($0.utf8) } == other.changedText.map { Array($0.utf8) }
      && changedTarget.map(\.value) == other.changedTarget.map(\.value)
  }
}
