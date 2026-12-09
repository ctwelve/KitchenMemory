// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation

/// Unsaved caption text belongs to one library window, independently of row and lifecycle views.
@MainActor
@Observable
final class SessionPhotoCaptionDrafts {
  struct Key: Hashable {
    let sessionID: CookingSession.ID
    let photoID: SessionPhoto.ID
  }

  struct Edit: Identifiable {
    let id: Key
    var text: String
  }

  private(set) var edits: [Edit] = []
  var finishWarning: CookingSession.ID?

  func text(for photoID: SessionPhoto.ID, sessionID: CookingSession.ID) -> String? {
    edits.first { $0.id == Key(sessionID: sessionID, photoID: photoID) }?.text
  }

  func update(_ text: String, photo: SessionPhoto, sessionID: CookingSession.ID) {
    let key = Key(sessionID: sessionID, photoID: photo.id)
    if text.utf8.elementsEqual((photo.caption ?? "").utf8) {
      discard(photo.id, sessionID: sessionID)
    } else if let index = edits.firstIndex(where: { $0.id == key }) {
      edits[index].text = text
    } else {
      edits.append(Edit(id: key, text: text))
    }
  }

  func permitsFinish(_ sessionID: CookingSession.ID) -> Bool {
    guard !edits.contains(where: { $0.id.sessionID == sessionID }) else {
      finishWarning = sessionID
      return false
    }
    return true
  }

  /// A completed Save cannot discard typing entered while its delivery was in flight.
  func didSave(_ text: String, photoID: SessionPhoto.ID, sessionID: CookingSession.ID) {
    guard self.text(for: photoID, sessionID: sessionID)?.utf8.elementsEqual(text.utf8) == true else { return }
    discard(photoID, sessionID: sessionID)
  }

  func discard(_ photoID: SessionPhoto.ID, sessionID: CookingSession.ID) {
    edits.removeAll { $0.id == Key(sessionID: sessionID, photoID: photoID) }
    if !edits.contains(where: { $0.id.sessionID == sessionID }), finishWarning == sessionID { finishWarning = nil }
  }

  func discardAll(in sessionID: CookingSession.ID) {
    edits.removeAll { $0.id.sessionID == sessionID }
    if finishWarning == sessionID { finishWarning = nil }
  }

  func reset() {
    edits = []
    finishWarning = nil
  }
}
