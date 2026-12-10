// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeSessionReferencesSection: View {
  let draft: RecipeEditingDraft
  @Environment(\.recipeSessionObservations) private var context
  @Environment(\.organizationHistory) private var history
  @State private var problem: LocalizedStringResource?

  var body: some View {
    if let context, !draft.finishedSessionReferences.isEmpty {
      Section {
        ForEach(draft.finishedSessionReferences) { group in
          CookedRecipeObservationReference(snapshot: group.snapshot, scale: group.workingScale)
          ForEach(group.entries) { entry in
            SessionObservationEntryLabel(entry: entry, snapshot: group.snapshot)
          }
          ForEach(group.photos) { photo in
            let incorporated = draft.containsGalleryPhoto(from: photo)
            VStack(alignment: .leading, spacing: 8) {
              SessionObservationPhotoLabel(photo: photo.photo, snapshot: group.snapshot,
                sessionID: group.source.sessionID, sessions: context.sessions, retainedJPEG: photo.jpeg)
              Button(.sessionObservationAddPhoto, systemImage: "photo.badge.plus") {
                incorporate(photo, from: group.id, context: context)
              }
              .disabled(draft.pendingSave != nil || incorporated)
              if incorporated { Text(.sessionObservationPhotoAdded).foregroundStyle(.secondary) }
            }
          }
        }
      } header: {
        Text(.sessionObservationDraftTitle)
      } footer: {
        Text(.sessionObservationReferenceHelp)
      }
      .alert(LocalizedStringResource.sessionObservationUnavailable,
             isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
        Button(.actionDone) { problem = nil }
      } message: {
        if let problem { Text(problem) }
      }
    }
  }

  private func incorporate(
    _ photo: RecipeSessionPhotoReference, from closure: SessionClosure.ID, context: RecipeSessionObservationEnvironment
  ) {
    guard let history else {
      problem = .sessionObservationSaveFailed
      return
    }
    history.enqueueDraftWork {
      do {
        let result = try await history.incorporateSessionPhoto(photo.id, from: closure, in: draft.id,
          using: context.sessions)
        switch result {
        case .accepted, .unchanged: break
        case .retentionFailed, .needsConfirmation: problem = .sessionObservationSaveFailed
        }
      } catch RecipeSessionObservationError.photoBytesUnavailable {
        problem = .sessionObservationWaitingPhoto
      } catch {
        problem = .sessionObservationSaveFailed
      }
    }
  }
}

struct RecipeSessionOriginBadge: View {
  let source: RecipeSessionSource?

  var body: some View {
    if let source {
      VStack(alignment: .leading, spacing: 4) {
        Label(.sessionObservationRecipeOrigin, systemImage: "clock.arrow.circlepath").font(.headline)
        Text(source.cookedTitle).foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)
    }
  }
}
