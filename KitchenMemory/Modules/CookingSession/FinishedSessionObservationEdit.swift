// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct FinishedSessionObservationEdit: View {
  let sessionID: CookingSession.ID
  @Environment(\.recipeSessionObservations) private var context
  @State private var isPresented = false

  var body: some View {
    if let context {
      Button(.recipeActionEdit) { isPresented = true }
        .accessibilityIdentifier("edit-from-finished-session")
        .sheet(isPresented: $isPresented) {
          SessionObservationSelectionSheet(sessionID: sessionID, context: context)
        }
    }
  }
}

private struct SessionObservationSelectionSheet: View {
  let sessionID: CookingSession.ID
  let context: RecipeSessionObservationEnvironment
  @Environment(\.dismiss) private var dismiss
  @Environment(\.organizationHistory) private var history
  @State private var review: RecipeSessionObservationReview?
  @State private var entries: Set<SessionEntry.ID> = []
  @State private var photos: Set<SessionPhoto.ID> = []
  @State private var failed = false
  @State private var restoring = false
  @State private var pendingRestore: RecipeRestoreCommand?

  var body: some View {
    NavigationStack {
      Form {
        if let review {
          Section {
            CookedRecipeObservationReference(snapshot: review.snapshot, scale: review.workingScale)
          } footer: {
            Text(.sessionObservationReferenceHelp)
          }
          entryChoices(review)
          photoChoices(review)
          editingActions(review)
        }
      }
      .navigationTitle(.sessionObservationReviewTitle)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
      }
      .alert(.sessionObservationUnavailable, isPresented: $failed) { Button(.actionDone) {} }
      .confirmationDialog(
        .recipeRestoreConfirmation,
        isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
        titleVisibility: .visible
      ) {
        Button(.recipeActionRestore) {
          if let pendingRestore { restore(pendingRestore) }
          pendingRestore = nil
        }
        Button(.actionCancel, role: .cancel) { pendingRestore = nil }
      }
    }
    .task { refresh() }
#if os(macOS)
    .frame(minWidth: 480, minHeight: 470)
#endif
  }

  @ViewBuilder
  private func entryChoices(_ review: RecipeSessionObservationReview) -> some View {
    if !review.entries.isEmpty {
      Section(.sessionEntrySection) {
        ForEach(review.entries) { entry in
          Toggle(isOn: selection(entry.id, in: $entries)) {
            SessionObservationEntryLabel(entry: entry, snapshot: review.snapshot)
          }
        }
      }
    }
  }

  @ViewBuilder
  private func photoChoices(_ review: RecipeSessionObservationReview) -> some View {
    if !review.photos.isEmpty {
      Section(.sessionObservationPhotos) {
        ForEach(review.photos) { photo in
          Toggle(isOn: selection(photo.id, in: $photos)) {
            SessionObservationPhotoLabel(photo: photo, snapshot: review.snapshot,
                                         sessionID: sessionID, sessions: context.sessions)
          }
        }
      }
    }
  }

  private func editingActions(_ review: RecipeSessionObservationReview) -> some View {
    Section {
      if review.originalRecipe == .available {
        Button(.sessionObservationEditOriginal) { begin(copy: false) }
      } else if review.originalRecipe == .deleted {
        Button(.sessionObservationRestoreOriginal) { prepareRestore(review.source.recipeID) }
          .disabled(restoring)
      } else {
        Text(.sessionObservationMissingOriginal).foregroundStyle(.secondary)
      }
      Button(.sessionObservationCreateNew) { begin(copy: true) }
        .disabled(!review.canCreateNewRecipe)
      if !review.canCreateNewRecipe {
        Text(.sessionObservationMissingRevision).foregroundStyle(.secondary)
      }
    }
  }

  private func selection<ID: Hashable>(_ id: ID, in values: Binding<Set<ID>>) -> Binding<Bool> {
    Binding(get: { values.wrappedValue.contains(id) }, set: { selected in
      if selected { values.wrappedValue.insert(id) } else { values.wrappedValue.remove(id) }
    })
  }

  private func refresh() {
    do {
      review = try context.library.drafts.reviewFinishedSession(sessionID, using: context.sessions)
    } catch { failed = true }
  }

  private func begin(copy: Bool) {
    let selected = RecipeSessionObservationSelection(
      closureID: review?.source.closureID, entries: entries, photos: photos
    )
    do {
      let owner = context.library.drafts
      let draft = if copy {
        try owner.createRecipeFromFinishedSession(sessionID, choosing: selected, using: context.sessions)
      } else {
        try owner.editFromFinishedSession(sessionID, choosing: selected, using: context.sessions)
      }
      guard context.library.resumeEditingDraft(draft.id) else { failed = true; return }
      dismiss()
    } catch {
      refresh()
      failed = true
    }
  }

  private func prepareRestore(_ id: Recipe.ID) {
    do {
      guard let item = context.library.deletedRecipes.first(where: { $0.id == id }) else {
        failed = true
        return
      }
      pendingRestore = try context.library.library.prepareRestoration(of: item)
    } catch { failed = true }
  }

  private func restore(_ command: RecipeRestoreCommand) {
    restoring = true
    Task {
      defer { restoring = false }
      let library = context.library.library
      do {
        if let history {
          guard await history.submitDisposition(.restore(command), library: library) else {
            failed = true
            return
          }
        } else {
          try library.restore(command)
        }
        context.library.reload()
        refresh()
      } catch { failed = true }
    }
  }
}
