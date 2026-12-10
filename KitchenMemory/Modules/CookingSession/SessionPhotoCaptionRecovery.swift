// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import SwiftUI

struct SessionPhotoCaptionRecovery: View {
  let edit: SessionPhotoCaptionDrafts.Edit
  let discard: () -> Void
  let copyFailed: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label(.sessionPhotosCaptionUnsavedTitle, systemImage: "exclamationmark.circle")
      Text(.sessionPhotosCaptionUnsavedInterrupted).font(.caption)
      Text(edit.text).textSelection(.enabled)
      HStack {
        Button(.sessionPhotosCaptionCopy) {
          if !CookingSessionClipboard.copy(edit.text) { copyFailed() }
        }
        Button(.sessionPhotosCaptionDiscard, role: .destructive, action: discard)
      }
    }
    .accessibilityElement(children: .contain)
  }
}
