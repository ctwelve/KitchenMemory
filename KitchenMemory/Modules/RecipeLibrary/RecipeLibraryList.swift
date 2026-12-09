// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct RecipeLibraryList: View {
  @Bindable var model: RecipeLibraryModel
  @Bindable var sessionModel: CookingSessionPresentationModel
  let locale: Locale
  let smartFolders: SmartFolderCatalog
  let smartFolderWindow: SmartFolderWindow
  let applyNavigationFocus: () -> Void
  let selectSession: (CookingSession.ID) -> Void

  var body: some View {
    let recipes = visibleRecipes
    VStack(spacing: 0) {
      if let organization = model.organization {
        if smartFolderWindow.id == nil { RecipeLibraryFilters(model: organization, locale: locale) }
        SmartFolderControls(catalog: smartFolders, window: smartFolderWindow,
                            organization: organization, locale: locale)
        if showsReturnToRecipe(recipes) {
          Button(.libraryReturnToDetail) {
            if model.navigation.reopenDetail() { applyNavigationFocus() }
          }
            .padding(.bottom, 8)
            .accessibilityIdentifier("return-to-recipe-detail")
        }
        Divider()
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {
          recipeSection(recipes)
        }
        .scrollTargetLayout()
        .padding(12)
      }
      .scrollPosition(id: Binding(get: { model.navigation.recipeListAnchor },
                                  set: { model.navigation.recipeListAnchor = $0 }), anchor: .top)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("recipe-list")
    .accessibilityLabel(Text(.libraryAccessibilityLabel))
    .navigationTitle(.libraryTitle)
    .overlay { if !model.hasLoaded { ProgressView(.libraryLoading) } }
    .alert(.recipeComparisonUnavailable, isPresented: $model.reconciliationFailed) {
      Button(.actionCancel, role: .cancel) {}
    } message: { Text(model.reconciliationFailureMessage) }
    .onChange(of: model.recipes.map(\.recipe.id), initial: true) { _, ids in
      sessionModel.refreshSidebarAssociations(for: ids)
    }
    .onChange(of: sessionModel.sessions.map(\.id)) { _, _ in
      sessionModel.refreshSidebarAssociations(for: model.recipes.map(\.recipe.id))
    }
  }

  private var visibleRecipes: [StoredRecipe] {
    guard smartFolderWindow.id != nil else {
      return model.organization?.recipes(model.recipes, locale: locale) ?? model.recipes
    }
    guard let folder = smartFolderWindow.selected(in: smartFolders),
          let definition = folder.definition, let snapshot = model.organization?.snapshot,
          definition.query.resolution(in: snapshot) == .resolved else { return [] }
    return (smartFolderWindow.working ?? definition.query).matches(model.recipes, organization: snapshot) ?? []
  }

  private func showsReturnToRecipe(_ recipes: [StoredRecipe]) -> Bool {
    switch model.navigation.destination {
    case .editor: return true
    case .recipe: return model.selectedRecipeID.map { id in !recipes.contains { $0.id == id } } ?? false
    default: return false
    }
  }

  @ViewBuilder
  private func recipeSection(_ recipes: [StoredRecipe]) -> some View {
    Section {
      if let issue = model.issue {
        unavailableLibrary(issue)
      } else if model.hasLoaded, model.recipes.isEmpty, model.visibleReconciliations.isEmpty {
        emptyLibrary
      } else {
        ForEach(smartFolderWindow.id == nil ? model.visibleReconciliations : [], id: \.recipeID) { comparison in
          Button {
            if model.beginReconciliation(comparison) { applyNavigationFocus() }
          } label: {
            VStack(alignment: .leading) {
              Label(.recipeComparisonTitle, systemImage: "arrow.triangle.branch")
              Text(comparison.revisions.map(\.title).joined(separator: " / "))
                .font(.caption).foregroundStyle(.secondary)
            }
          }
          .accessibilityIdentifier("reconcile-recipe-\(comparison.recipeID.rawValue.uuidString)")
        }
        if recipes.isEmpty {
          ContentUnavailableView(.libraryNoMatchesTitle, systemImage: "line.3.horizontal.decrease",
                                 description: Text(.libraryNoMatchesMessage))
        }
        ForEach(recipes, id: \.recipe.id) { storedRecipe in
          recipeRow(storedRecipe)
        }
      }
    } header: {
      Text(.sessionDiscoveryRecipes)
        .accessibilityIdentifier("recipe-library-ready")
    }
  }

  @ViewBuilder
  private func recipeRow(_ storedRecipe: StoredRecipe) -> some View {
    if let organization = model.organization, organization.selecting {
      Toggle(storedRecipe.revision.title, isOn: Binding(get: {
        organization.selectedRecipes.contains(storedRecipe.id)
      }, set: { selected in
        if selected {
          organization.selectedRecipes.insert(storedRecipe.id)
        } else {
          organization.selectedRecipes.remove(storedRecipe.id)
        }
      }))
    }
    Button {
      if model.selectRecipeForReading(storedRecipe.id) { applyNavigationFocus() }
    } label: {
      RecipeRow(storedRecipe: storedRecipe)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(model.selectedRecipeID == storedRecipe.id ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear),
                    in: .rect(cornerRadius: 6))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(model.selectedRecipeID == storedRecipe.id ? .isSelected : [])
    .id(storedRecipe.id)
    .draggable("km-recipe:" + storedRecipe.id.rawValue.uuidString)
    .contextMenu {
      if let organization = model.organization {
        RecipeOrganizationMenus(model: organization, recipeIDs: [storedRecipe.id])
      }
    }
    .accessibilityIdentifier("recipe-row-\(storedRecipe.recipe.id.rawValue.uuidString)")
    ForEach(sessionModel.sidebarSessions(for: storedRecipe.recipe.id), id: \.id) { session in
      Button {
        selectSession(session.id)
      } label: {
        CookingSessionRow(session: session)
          .padding(.leading, 24)
      }
      .buttonStyle(.borderless)
      .accessibilityIdentifier("session-row-\(session.id.rawValue.uuidString)")
    }
  }

  private func unavailableLibrary(_ issue: RecipeLibraryIssue) -> some View {
    ContentUnavailableView {
      Label(.libraryUnavailableTitle, systemImage: "exclamationmark.triangle")
    } description: {
      Text(issue.message(locale: locale))
    } actions: {
      Button(.actionTryAgain) { model.retryCurrentIssue() }
    }
  }

  private var emptyLibrary: some View {
    ContentUnavailableView(
      .libraryEmptyTitle,
      systemImage: "book.closed",
      description: Text(.libraryEmptyMessage)
    )
  }
}
