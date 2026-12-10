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
    var observedCaption: String?
    var pendingSave: (id: UUID, text: String)?

    func observes(_ caption: String?) -> Bool {
      observedCaption.map { Data($0.utf8) } == caption.map { Data($0.utf8) }
    }
  }

  private(set) var edits: [Edit] = []
  var finishWarning: CookingSession.ID?

  func edit(for photoID: SessionPhoto.ID, sessionID: CookingSession.ID) -> Edit? {
    edits.first { $0.id == Key(sessionID: sessionID, photoID: photoID) }
  }

  func text(for photoID: SessionPhoto.ID, sessionID: CookingSession.ID) -> String? {
    edit(for: photoID, sessionID: sessionID)?.text
  }

  func update(_ text: String, photo: SessionPhoto, sessionID: CookingSession.ID) {
    let key = Key(sessionID: sessionID, photoID: photo.id)
    let index = edits.firstIndex { $0.id == key }
    let currentEdit = index.map { edits[$0] }
    let observedCaption = currentEdit.map(\.observedCaption) ?? photo.caption
    if currentEdit?.pendingSave == nil, text.utf8.elementsEqual((observedCaption ?? "").utf8),
       photo.caption.map({ Data($0.utf8) }) == observedCaption.map({ Data($0.utf8) }) {
      discard(photo.id, sessionID: sessionID)
    } else if let index {
      edits[index].text = text
    } else {
      edits.append(Edit(id: key, text: text, observedCaption: photo.caption))
    }
  }

  func permitsFinish(_ sessionID: CookingSession.ID) -> Bool {
    guard !edits.contains(where: { $0.id.sessionID == sessionID }) else {
      finishWarning = sessionID
      return false
    }
    return true
  }

  func beginSave(_ text: String, photoID: SessionPhoto.ID, sessionID: CookingSession.ID) -> UUID? {
    let key = Key(sessionID: sessionID, photoID: photoID)
    guard let index = edits.firstIndex(where: { $0.id == key }) else { return nil }
    let saveID = UUID()
    edits[index].pendingSave = (saveID, text)
    return saveID
  }

  /// A completed Save cannot discard typing entered while its delivery was in flight.
  func completeSave(_ saveID: UUID, photoID: SessionPhoto.ID, sessionID: CookingSession.ID, accepted: Bool) {
    let key = Key(sessionID: sessionID, photoID: photoID)
    guard let index = edits.firstIndex(where: { $0.id == key }),
          let submitted = edits[index].pendingSave, submitted.id == saveID else { return }
    edits[index].pendingSave = nil
    guard accepted else { return }
    if edits[index].text.utf8.elementsEqual(submitted.text.utf8) {
      discard(photoID, sessionID: sessionID)
    } else {
      edits[index].observedCaption = submitted.text.isEmpty ? nil : submitted.text
    }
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
