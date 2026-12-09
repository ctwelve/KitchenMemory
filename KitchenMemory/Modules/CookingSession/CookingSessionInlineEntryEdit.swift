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

  init(entryID: SessionEntry.ID) {
    self.entryID = entryID
  }

  var hasChanges: Bool { changedText != nil || changedTarget != nil }

  func displayed(over current: SessionEntry) -> SessionEntry {
    SessionEntry(id: entryID, target: changedTarget.map(\.value) ?? current.target, text: changedText ?? current.text)
  }

  mutating func updateText(_ text: String, comparedTo current: SessionEntry) {
    changedText = text.utf8.elementsEqual(current.text.utf8) ? nil : text
  }

  mutating func updateTarget(_ target: SessionProgressTarget?, comparedTo current: SessionEntry) {
    changedTarget = target == current.target ? nil : TargetChange(value: target)
  }

  /// An accepted Save only closes the same editor if no newer edit replaced it.
  func isSameDraft(as other: Self) -> Bool {
    editorID == other.editorID && changedText.map { Array($0.utf8) } == other.changedText.map { Array($0.utf8) }
      && changedTarget.map(\.value) == other.changedTarget.map(\.value)
  }
}
