// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct SessionObservationEntryLabel: View {
  let entry: SessionEntry
  let snapshot: ExecutionSnapshot
  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(entry.text).textSelection(.enabled)
      if let target = entry.target {
        Text(SessionEntryTargetPresentation(snapshot: snapshot, locale: locale).label(for: target))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }
}

struct SessionObservationPhotoLabel: View {
  let photo: SessionPhoto
  let snapshot: ExecutionSnapshot
  let sessionID: CookingSession.ID
  let sessions: CookingSessions
  var retainedPhoto: RecipeSessionPhotoReference?
  @Environment(\.storeRefresh) private var storeRefresh
  @Environment(\.locale) private var locale
  @State private var loadedJPEG: Data?

  var body: some View {
    let image = PrivatePhotoPresentation.image(verifiedBytes: loadedJPEG)
    HStack(spacing: 12) {
      if let image {
        image.resizable().scaledToFill()
          .frame(width: 56, height: 56)
          .clipShape(.rect(cornerRadius: 8))
          .accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 4) {
        if let caption = photo.caption, !caption.isEmpty {
          Text(caption)
        } else {
          Text(.sessionObservationUncaptionedPhoto)
        }
        if let target = photo.target {
          Text(SessionEntryTargetPresentation(snapshot: snapshot, locale: locale).label(for: target))
            .foregroundStyle(.secondary)
        }
        if image == nil {
          Text(loadedJPEG == nil && retainedPhoto?.jpeg == nil
            ? .sessionObservationWaitingPhoto : .sessionPhotosUnavailable)
            .font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .task(id: PhotoLoad(retainedPhoto: retainedPhoto, revision: storeRefresh?.revision)) {
      if let retainedPhoto {
        loadedJPEG = try? retainedPhoto.resolvedJPEG(in: sessionID, using: sessions)
      } else {
        loadedJPEG = try? sessions.photoBytes(photo, sessionID: sessionID)
      }
    }
  }

  private struct PhotoLoad: Equatable {
    let retainedPhoto: RecipeSessionPhotoReference?
    let revision: Int?
  }
}

struct CookedRecipeObservationReference: View {
  let snapshot: ExecutionSnapshot
  let scale: SessionWorkingScale?
  @Environment(\.locale) private var locale

  var body: some View {
    DisclosureGroup(.sessionObservationCookedVersion) {
      VStack(alignment: .leading, spacing: 8) {
        Text(snapshot.title).font(.headline)
        if let yield = scale?.workingYield?.originalText ?? snapshot.baseYield?.originalText {
          Text(yield).foregroundStyle(.secondary)
        }
        ingredients
        instructions
      }
      .textSelection(.enabled)
    }
  }

  private var ingredients: some View {
    ForEach(Array(snapshot.ingredientSections.enumerated()), id: \.offset) { _, section in
      if let title = section.title { Text(title).font(.headline) }
      ForEach(section.ingredients) { ingredient in
        let formatter = RecipePresentationFormatter(locale: locale)
        VStack(alignment: .leading) {
          Text(formatter.ingredient(ingredient.value))
          if let working = scale?.quantities.first(where: { $0.ingredientID == ingredient.id }),
             working.quantity != ingredient.value.quantity, let amount = formatter.quantity(working.quantity) {
            Text(.sessionObservationWorkingAmount(value: [amount, ingredient.value.unitText].compactMap { $0 }
              .joined(separator: " ")))
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
      }
    }
  }

  private var instructions: some View {
    ForEach(Array(snapshot.instructionSections.enumerated()), id: \.offset) { _, section in
      if let title = section.title { Text(title).font(.headline) }
      ForEach(section.steps) { step in Text(step.value.text) }
    }
  }
}
