// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeMediaEditorView: View {
  @Bindable var editor: RecipeEditingModel
  @Environment(\.organizationHistory) private var history
  @State private var fallback: RecipeDraftPhotoFallback?
  @State private var retentionFailed = false

  var body: some View {
    Section(.recipeMediaHeroTitle) {
      if let hero = editor.session.media?.first(where: { $0.role == .hero }) {
        RecipeImage(media: hero, contentMode: .fit)
          .frame(maxHeight: 240)
        EditorTextField(.recipeMediaDescription, text: Binding(
          get: { hero.accessibilityLabel ?? "" },
          set: { value in
            editor.session.setMediaDescription(value, for: hero.id)
          }
        ), multiline: true)
        Button(.recipeMediaRemoveHero, role: .destructive) { submit(.removeHero) }
          .accessibilityIdentifier("recipe-media-remove-hero")
      }
      RecipeImageImportButton(title: .recipeMediaChooseHero, allowsMultipleSelection: false) { images in
        guard let data = images.first else { return }
        submit(.replaceHero(data))
      }
      .accessibilityIdentifier("recipe-media-choose-hero")
    }
    .confirmationDialog(.recipeDraftPhotoUndoUnavailable, isPresented: confirmsUnrecordedPhotoChange,
                        titleVisibility: .visible, presenting: fallback) { pending in
      Button(pending.isReplacement ? .recipeDraftPhotoReplaceWithoutUndo : .recipeDraftPhotoRemoveWithoutUndo,
             role: .destructive) {
        _ = history?.confirmDraftPhoto(pending)
        fallback = nil
      }
      Button(.actionCancel, role: .cancel) { fallback = nil }
    } message: { _ in Text(.recipeDraftPhotoRetentionMessage) }

    RecipeGalleryEditorView(session: $editor.session, submit: submit)
      .alert(.recipeDraftPhotoUndoUnavailable, isPresented: $retentionFailed) {
        Button(.actionCancel, role: .cancel) {}
      } message: {
        Text(.recipeDraftPhotoAddFailed)
      }
  }

  private var confirmsUnrecordedPhotoChange: Binding<Bool> {
    Binding(get: { fallback != nil }, set: { if !$0 { fallback = nil } })
  }

  private func submit(_ command: RecipeDraftPhotoCommand) {
    guard let history else { return }
    history.enqueueDraftWork {
      switch await history.editDraftPhoto(editor.id, command: command) {
      case .needsConfirmation(let pending): fallback = pending
      case .retentionFailed: retentionFailed = true
      case .accepted, .unchanged: break
      }
    }
  }
}
