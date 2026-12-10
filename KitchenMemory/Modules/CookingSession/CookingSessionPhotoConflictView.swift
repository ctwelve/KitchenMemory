// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct CookingSessionPhotoConflictView: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  let id: SessionPhoto.ID
  let factIDs: [SessionFact.ID]
  let values: [SessionPhoto?]
  @Environment(\.locale) private var locale
  @State private var withdrawal: SessionPhotoConflictResolution?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(.sessionPhotosConflict).font(.subheadline)
      if let photo = versions.first {
        SessionPhotoThumbnail(photo: photo, bytes: try? model.service.photoBytes(photo, sessionID: session.id))
          .accessibilityHidden(true)
      }
      if session.disposition == .ordinary {
        if session.lifecycle == .stopped {
          Button(.sessionPhotosConflictResume) {
            if model.currentSessionID == session.id { model.resumeCurrentSession() }
          }
            .disabled(model.hasPendingDeliveryWork)
        } else if session.lifecycle == .active {
          choices
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("session-photo-conflict")
    .confirmationDialog(.sessionPhotosWithdraw, isPresented: Binding(
      get: { withdrawal != nil }, set: { if !$0 { withdrawal = nil } }
    ), presenting: withdrawal) { resolution in
      Button(.sessionPhotosWithdraw, role: .destructive) {
        _ = model.resolvePhotoConflict(resolution, in: session.id)
      }
      Button(.actionCancel, role: .cancel) {}
    }
  }

  private var choices: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(Array(versions.enumerated()), id: \.offset) { _, photo in
        Button {
          _ = model.resolvePhotoConflict(resolution(keeping: photo), in: session.id)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(.sessionPhotosConflictKeep).font(.subheadline.weight(.semibold))
            if let caption = photo.caption { Text(caption) } else { Text(.sessionPhotosCaptionNone) }
            Label(targetLabel(photo.target), systemImage: "scope")
              .font(.footnote).foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("keep-session-photo-version")
      }
      Button(.sessionPhotosWithdraw, role: .destructive) { withdrawal = resolution(keeping: nil) }
    }
    .disabled(model.hasPendingDeliveryWork)
  }

  private var versions: [SessionPhoto] {
    values.compactMap { $0 }.reduce(into: []) { photos, photo in
      if !photos.contains(photo) { photos.append(photo) }
    }
  }

  private func resolution(keeping photo: SessionPhoto?) -> SessionPhotoConflictResolution {
    .init(replacement: .init(id: id, photo: photo), observedFactIDs: factIDs)
  }

  private func targetLabel(_ target: SessionProgressTarget?) -> String {
    guard let target else { return LocalizedStringResource.sessionEntryTargetNone.localized(for: locale) }
    return SessionEntryTargetPresentation(snapshot: session.snapshot, locale: locale).label(for: target)
  }
}
