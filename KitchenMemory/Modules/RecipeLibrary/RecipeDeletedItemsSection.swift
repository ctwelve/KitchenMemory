// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct RecipeDeletedItemsSection: View {
  @Bindable var model: RecipeLibraryModel
  var selectedID: Recipe.ID?
  @Environment(\.organizationHistory) private var history
  @State private var pendingRestore: RecipeRestoreCommand?

  var body: some View {
    ForEach(model.deletedRecipes.filter { selectedID == nil || $0.id == selectedID }) { item in
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 4) {
          if let recipe = item.recoverableRecipe {
            Text(recipe.current.title).font(.headline)
            Text(.recipeDeletedLabel).font(.caption).foregroundStyle(.secondary)
          } else {
            Text(.recipeDeletedFallback).font(.headline)
            Text(message(for: item)).foregroundStyle(.secondary)
          }
        }
        Spacer()
        if item.recoverableRecipe != nil {
          Button(.recipeActionRestore) {
            pendingRestore = try? model.library.prepareRestoration(of: item)
          }
          .disabled(model.pendingDisposition != nil)
          .accessibilityIdentifier("restore-recipe-\(item.id.rawValue.uuidString)")
        } else if let comparison = model.reconciliations.first(where: { $0.recipeID == item.id }) {
          Button(.recipeComparisonTitle) { model.beginReconciliation(comparison) }
        } else {
          Button(.actionTryAgain) { model.reload() }
        }
      }
      .padding(16)
      .background(Color("ContentSurface"), in: .rect(cornerRadius: 12))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("deleted-recipe-\(item.id.rawValue.uuidString)")
    }
    .confirmationDialog(
      .recipeRestoreConfirmation,
      isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
      titleVisibility: .visible
    ) {
      Button(.recipeActionRestore) {
        if let pendingRestore { model.restoreRecipe(pendingRestore, history: history) }
        pendingRestore = nil
      }
      Button(.actionCancel, role: .cancel) { pendingRestore = nil }
    }
  }

  private func message(for item: DeletedRecipe) -> LocalizedStringResource {
    if case .unavailable = item.authority { return .recipeDeletedWaiting }
    return .recipeDeletedRecovery
  }
}

struct RecipeDeletionPresentation: ViewModifier {
  @Bindable var model: RecipeLibraryModel
  let recipe: StoredRecipe
  @Environment(\.organizationHistory) private var history
  @State private var pendingDelete: RecipeDeleteCommand?
  @State private var dependentNames: [String]?
  @State private var cannotVerifyDependents = false
  @State private var mergePreview: RecipeComponentMergePreview?
  @State private var mergeError: LocalizedStringResource?
  @State private var merging = false

  func body(content: Content) -> some View {
    content
      .toolbar {
        deletionControl
      }
      .confirmationDialog(
        .recipeDeleteConfirmation,
        isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
        titleVisibility: .visible
      ) {
        Button(.recipeActionDelete, role: .destructive) {
          if let pendingDelete { model.deleteRecipe(pendingDelete, history: history) }
          pendingDelete = nil
        }
        Button(.actionCancel, role: .cancel) { pendingDelete = nil }
      } message: {
        Text(.recipeDeleteMessage)
      }
      .alert(.recipeComponentDeletionBlocked, isPresented: Binding(
        get: { dependentNames != nil || cannotVerifyDependents },
        set: { if !$0 { dependentNames = nil; cannotVerifyDependents = false } }
      )) {
        if dependentNames != nil, history != nil {
          Button(.recipeComponentMergeReview) { reviewMerge() }
        }
        Button(.actionCancel, role: .cancel) {}
      } message: {
        if let dependentNames, !dependentNames.isEmpty {
          Text(.recipeComponentDeletionParents)
          Text(dependentNames.joined(separator: ", "))
        } else {
          Text(.recipeComponentDeletionUnavailable)
        }
      }
      .sheet(item: $mergePreview) { preview in
        RecipeComponentMergeSheet(preview: preview) {
          mergePreview = nil
          confirmMerge(preview)
        }
      }
      .alert(.recipeComponentMergeUnavailable,
        isPresented: Binding(get: { mergeError != nil }, set: { if !$0 { mergeError = nil } })) {
        Button(.actionCancel, role: .cancel) { mergeError = nil }
      } message: {
        if let mergeError { Text(mergeError) }
      }
  }

  @ToolbarContentBuilder
  private var deletionControl: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button(role: .destructive) {
        prepareDeletion()
      } label: {
        Label(.recipeActionDelete, systemImage: "trash")
      }
      .disabled(model.pendingDisposition != nil || merging)
      .accessibilityIdentifier("delete-recipe")
    }
  }

  private func prepareDeletion() {
    do {
      let dependents = try model.library.componentDependents(of: recipe.id)
      if dependents.isEmpty {
        pendingDelete = model.library.prepareDeletion(of: recipe.id)
      } else {
        dependentNames = dependents.map(\.revision.title)
      }
    } catch {
      cannotVerifyDependents = true
    }
  }

  private func reviewMerge() {
    pendingDelete = nil
    guard let history, !merging else { return }
    merging = true
    Task {
      defer { merging = false }
      await history.waitForDraftCommands()
      await history.open()
      do {
        mergePreview = try history.history.previewComponentMerge(recipe.id)
      } catch RecipeComponentMergeError.retainedDraft {
        mergeError = .recipeComponentMergeDraft
      } catch RecipeComponentMergeError.unresolvedScale {
        mergeError = .recipeComponentMergeScale
      } catch {
        mergeError = .recipeComponentMergeChanged
      }
    }
  }

  private func confirmMerge(_ preview: RecipeComponentMergePreview) {
    guard let history, !merging else { return }
    merging = true
    Task {
      defer { merging = false }
      await history.waitForDraftCommands()
      if await history.confirmComponentMerge(preview) {
        model.reload()
      } else if !history.failed {
        mergeError = .recipeComponentMergeChanged
      }
    }
  }
}
