// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct RecipeClaimReadingSection: View {
  let revision: RecipeRevision

  var body: some View {
    if let claims = revision.attributedClaims, !claims.isEmpty {
      let context = revision.claimReviewContext
      VStack(alignment: .leading, spacing: 12) {
        Text(.recipeClaimsTitle).font(.headline).accessibilityHeading(.h2)
        Text(.recipeClaimsExplanatoryNote).font(.caption).foregroundStyle(.secondary)
        ForEach(claims) { claim in RecipeClaimDisclosure(claim: claim, needsReview: claim.needsReview(in: context)) }
      }
    }
  }
}

struct RecipeClaimEditor: View {
  let editor: RecipeEditingModel

  @Environment(\.organizationHistory) private var history
  @State private var correction: Correction?
  @State private var removal: RecipeClaim?

  var body: some View {
    if let claims = editor.session.attributedClaims, !claims.isEmpty {
      let context = editor.session.claimReviewContext
      Section {
        Text(.recipeClaimsExplanatoryNote).font(.caption).foregroundStyle(.secondary)
        ForEach(claims) { claim in
          let needsReview = claim.needsReview(in: context)
          RecipeClaimDisclosure(claim: claim, needsReview: needsReview)
          if !editor.isImportCandidate { claimActions(claim, needsReview: needsReview) }
        }
      } header: {
        Text(.recipeClaimsTitle)
      }
      .sheet(item: $correction) { value in
        RecipeClaimCorrectionForm(claim: value.claim) { wording, basis, author in
          editor.perform(.correctClaim(value.claim, context: value.context, wording: wording,
            basis: basis, author: author), history: history)
        }
      }
      .confirmationDialog(.recipeClaimsRemove, isPresented: isRemoving, titleVisibility: .visible) {
        Button(.recipeClaimsRemove, role: .destructive) {
          if let removal { editor.perform(.removeClaim(removal), history: history) }
          removal = nil
        }
        Button(.actionCancel, role: .cancel) { removal = nil }
      }
    }
  }

  private var isRemoving: Binding<Bool> {
    Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })
  }

  private func claimActions(_ claim: RecipeClaim, needsReview: Bool) -> some View {
    Menu {
      if needsReview {
        Button(.recipeClaimsReaffirm) {
          if let context = editor.session.claimReviewContext {
            editor.perform(.reaffirmClaim(claim, context: context), history: history)
          }
        }
      }
      Button(.recipeClaimsCorrect) {
        if let context = editor.session.claimReviewContext { correction = Correction(claim: claim, context: context) }
      }
      Button(.recipeClaimsRemove, role: .destructive) { removal = claim }
    } label: {
      Label(.recipeClaimsReview, systemImage: "ellipsis.circle")
    }
    .disabled(history?.ready != true || editor.pendingSave != nil)
  }

  private struct Correction: Identifiable {
    let claim: RecipeClaim
    let context: RecipeClaimReviewContext
    var id: UUID { claim.id }
  }
}

private struct RecipeClaimDisclosure: View {
  let claim: RecipeClaim
  let needsReview: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(claim.kind == .nutrition ? .recipeClaimsNutrition : .recipeClaimsDietary).font(.subheadline.bold())
      if let field = claim.sourceField { Text(field).font(.caption).foregroundStyle(.secondary) }
      Text(claim.wording)
      if let basis = claim.basis { LabeledContent(.recipeClaimsBasis) { Text(basis) } }
      switch claim.attribution {
      case .supplied(let source):
        LabeledContent(.recipeClaimsSupplied) {
          Text([source.title, source.authorName, source.publisherName, source.canonicalURL?.absoluteString]
            .compactMap { $0 }.joined(separator: " · "))
        }
      case .cook(let author):
        if let author { LabeledContent(.recipeClaimsCookAuthored) { Text(author) } } else {
          Text(.recipeClaimsCookAuthored)
        }
      }
      if needsReview {
        Label(.recipeClaimsNeedsReview, systemImage: "exclamationmark.circle")
      } else if claim.wasReaffirmed {
        Text(.recipeClaimsReaffirmed).foregroundStyle(.secondary)
      }
    }
    .accessibilityElement(children: .contain)
  }
}

private struct RecipeClaimCorrectionForm: View {
  @Environment(\.dismiss) private var dismiss
  @State private var wording: String
  @State private var basis: String
  @State private var author = ""
  let accept: (String, String?, String?) -> Void

  init(claim: RecipeClaim, accept: @escaping (String, String?, String?) -> Void) {
    _wording = State(initialValue: claim.wording)
    _basis = State(initialValue: claim.basis ?? "")
    self.accept = accept
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField(.recipeClaimsWording, text: $wording, axis: .vertical)
        TextField(.recipeClaimsBasis, text: $basis)
        TextField(.recipeClaimsAuthor, text: $author)
      }
      .navigationTitle(.recipeClaimsCorrect)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(.recipeClaimsCorrect) {
            accept(wording, basis, author)
            dismiss()
          }
          .disabled(wording.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }
  }
}
