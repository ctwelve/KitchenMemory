// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct CookingSessionPhotoRow: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  let photo: SessionPhoto
  @State private var editingCaption = false
  @State private var confirmsCaptionDiscard = false
  @State private var confirmsWithdrawal = false
  @State private var captionReplacement: SessionPhoto?
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history
  @Environment(\.sessionPhotoCaptions) private var photoCaptions

  private var draft: SessionPhotoCaptionDrafts.Edit? { photoCaptions?.edit(for: photo.id, sessionID: session.id) }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SessionPhotoThumbnail(photo: photo, bytes: try? model.service.photoBytes(photo, sessionID: session.id))
      if let caption = photo.caption { Text(caption).textSelection(.enabled) }
      if let target = photo.target { Text(targets.label(for: target)).font(.footnote).foregroundStyle(.secondary) }
      if session.lifecycle == .active && session.disposition == .ordinary {
        HStack {
          Button(.sessionPhotosEditCaption) { editingCaption = true }
            .disabled(photoCaptions == nil)
          Menu(.sessionEntryActionRetarget) {
            Button(.sessionEntryTargetNone) { retarget(nil) }
            ForEach(targets.options) { option in
              Button(option.label) { retarget(option.target) }
            }
          }
          Button(.sessionPhotosWithdraw, role: .destructive) { confirmsWithdrawal = true }
        }
        .disabled(history == nil || model.hasPendingDeliveryWork)
        if editingCaption || draft != nil { captionEditor }
      }
    }
    .onDisappear { clearCaptionGuard() }
    .confirmationDialog(.sessionPhotosCaptionUnsavedTitle, isPresented: $confirmsCaptionDiscard,
                        titleVisibility: .visible) {
      Button(.sessionPhotosCaptionDiscard, role: .destructive) { endCaptionEditing() }
      Button(.actionCancel, role: .cancel) {}
    }
    .confirmationDialog(.sessionPhotosWithdraw, isPresented: $confirmsWithdrawal) {
      Button(.sessionPhotosWithdraw, role: .destructive) {
        if let history {
          _ = model.submitPhotoHistory(.withdraw(photo.id), sessionID: session.id, history: history)
        }
      }
      Button(.actionCancel, role: .cancel) {}
    }
    .confirmationDialog(.sessionPhotosCaptionChanged, isPresented: Binding(
      get: { captionReplacement != nil }, set: { if !$0 { captionReplacement = nil } }
    ), titleVisibility: .visible, presenting: captionReplacement) { current in
      Button(.sessionEntryActionSave) { saveCaption(observing: current.caption) }
      Button(.actionCancel, role: .cancel) {}
    } message: { current in
      if let caption = current.caption { Text(caption) } else { Text(.sessionPhotosCaptionNone) }
    }
  }

  private var captionEditor: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField(.sessionPhotosCaption, text: Binding(get: { draft?.text ?? photo.caption ?? "" }, set: { value in
        photoCaptions?.update(value, photo: photo, sessionID: session.id)
        if draft != nil {
          history?.editingPhotoID = photo.id
          history?.editingPhotoSessionID = session.id
          history?.refreshAvailability()
        } else { clearCaptionGuard() }
      }))
      HStack {
        Button(.actionCancel, role: .cancel) {
          if draft != nil { confirmsCaptionDiscard = true } else { endCaptionEditing() }
        }
        Button(.sessionEntryActionSave) {
          guard let draft else { endCaptionEditing(); return }
          if draft.observes(photo.caption) {
            saveCaption(observing: draft.observedCaption)
          } else {
            captionReplacement = photo
          }
        }
        .disabled(history == nil || model.hasPendingDeliveryWork)
      }
    }
  }

  private func endCaptionEditing() {
    editingCaption = false
    photoCaptions?.discard(photo.id, sessionID: session.id)
    clearCaptionGuard()
  }

  private func clearCaptionGuard() {
    guard let history, history.editingPhotoSessionID == session.id, history.editingPhotoID == photo.id else { return }
    history.editingPhotoSessionID = nil
    history.editingPhotoID = nil
    history.refreshAvailability()
  }

  private var targets: SessionEntryTargetPresentation {
    SessionEntryTargetPresentation(snapshot: session.snapshot, locale: locale)
  }

  private func retarget(_ target: SessionProgressTarget?) {
    guard let history else { return }
    _ = model.submitPhotoHistory(.changeTarget(photo.id, from: photo.target, replacement: target),
      sessionID: session.id, history: history)
  }

  private func saveCaption(observing observed: String?) {
    guard let history, let photoCaptions, let text = draft?.text else { return }
    photoCaptions.beginSave(text, photoID: photo.id, sessionID: session.id)
    let operation = SessionPhotoHistoryOperation.changeCaption(photo.id, from: observed,
      replacement: text.isEmpty ? nil : text)
    let submitted = model.submitPhotoHistory(operation,
      sessionID: session.id, history: history) { accepted in
      if accepted || history.pendingSessionID != session.id {
        photoCaptions.completeSave(text, photoID: photo.id, sessionID: session.id, accepted: accepted)
      }
      if accepted, draft == nil { editingCaption = false; clearCaptionGuard() }
    }
    if !submitted {
      photoCaptions.completeSave(text, photoID: photo.id, sessionID: session.id, accepted: false)
    }
  }
}

struct SessionPhotoThumbnail: View {
  let photo: SessionPhoto
  let bytes: Data?

  var body: some View {
    if let bytes, let image = RecipePrivateImage.image(for: RecipeMedia(role: .gallery,
      imageData: bytes, accessibilityLabel: photo.caption)) {
      image.resizable().scaledToFit().frame(maxHeight: 180)
    } else {
      Label(.sessionPhotosUnavailable, systemImage: "photo.badge.exclamationmark").foregroundStyle(.secondary)
    }
  }
}
