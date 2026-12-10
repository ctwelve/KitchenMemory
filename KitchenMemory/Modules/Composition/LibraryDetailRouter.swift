// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct LibraryDetailRouter: View {
  @Environment(\.storeRefresh) private var storeRefresh
  @Bindable var libraryModel: RecipeLibraryModel
  @Bindable var sessionModel: CookingSessionPresentationModel
  var presentsEditor = true
  var planRecipe: (StoredRecipe) -> Void = { _ in }
  private var actions: LibraryCommandActions {
    LibraryCommandActions(library: libraryModel, sessions: sessionModel, storeRefresh: storeRefresh)
  }

  @ViewBuilder
  var body: some View {
    switch libraryModel.navigation.destination {
    case .editor:
      if presentsEditor, let editor = libraryModel.editor {
        RecipeEditingDestination(model: libraryModel, editor: editor)
      }
    case .drafts:
      selectionPlaceholder
    case .finished:
      if let finishedSession = sessionModel.observedFinishedSession {
        FinishedCookingSessionView(model: sessionModel, session: finishedSession)
      } else if sessionModel.displayedSessionIsDeleted {
        deletedSessionPlaceholder
      }
    case .deletedItems, .recovery:
      LibraryAuxiliaryDetail(library: libraryModel, sessions: sessionModel)
    case .history:
      selectionPlaceholder
    case .session:
      if let session = sessionModel.currentSession {
        CookingSessionView(model: sessionModel, session: session, embedsInNavigationStack: false)
          .id(session.id)
      } else if sessionModel.displayedSessionIsDeleted {
        deletedSessionPlaceholder
      }
    case .recipe:
      recipeContent
    }
  }

  private var deletedSessionPlaceholder: some View {
    ContentUnavailableView(.sessionDeletedDestinationTitle, systemImage: "trash",
                           description: Text(.sessionDeletedDestinationMessage))
      .accessibilityIdentifier("deleted-session-placeholder")
  }

  private var selectionPlaceholder: some View {
    ContentUnavailableView(.librarySelectionEmptyTitle, systemImage: "sidebar.left",
                           description: Text(.librarySelectionEmptyMessage))
  }

  @ViewBuilder
  private var recipeContent: some View {
    if let selectedRecipe = libraryModel.selectedRecipe {
      RecipeDetailView(storedRecipe: selectedRecipe, componentLibrary: libraryModel.library)
        .id(selectedRecipe.id)
        .safeAreaInset(edge: .top, alignment: .leading) {
          if let organization = libraryModel.organization {
            RecipeOrganizationSummary(model: organization, recipeID: selectedRecipe.id).padding(.horizontal)
          }
        }
        .modifier(RecipeDeletionPresentation(model: libraryModel, recipe: selectedRecipe))
        .toolbar {
          if let organization = libraryModel.organization {
            ToolbarItem(placement: .primaryAction) {
              Menu(.organizationTitle, systemImage: "folder") {
                RecipeOrganizationMenus(model: organization, recipeIDs: [selectedRecipe.id])
              }
            }
            ToolbarItem(placement: .secondaryAction) { OrganizationManagementButton(model: organization) }
          }
          if let comparison = libraryModel.reconciliations.first(where: { $0.recipeID == selectedRecipe.id }) {
            ToolbarItem(placement: .primaryAction) {
              Button { libraryModel.beginReconciliation(comparison) } label: {
                Label(.recipeComparisonTitle, systemImage: "arrow.triangle.branch")
              }
            }
          }
          ToolbarItem(placement: .primaryAction) {
            Button { actions.perform(.recipeHistory) } label: {
              Label(.sessionHistoryRecipeTitle, systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("recipe-session-history")
            .help(Text(.sessionHistoryRecipeTitle))
            .disabled(!actions.canPerform(.recipeHistory))
          }
          ToolbarItem(placement: .secondaryAction) {
            RecipeExportButton(model: libraryModel, recipe: selectedRecipe)
          }
          ToolbarItem(placement: .secondaryAction) {
            Button(PlanningString.planThisRecipe, systemImage: "calendar.badge.plus") { planRecipe(selectedRecipe) }
          }
          ToolbarItem(placement: .primaryAction) {
            Button { actions.perform(.startCooking) } label: {
              Label(.sessionActionStart, systemImage: "flame")
            }
            .accessibilityIdentifier("start-cooking")
            .help(Text(.sessionActionStart))
            .disabled(!actions.canPerform(.startCooking))
          }
          ToolbarItem(placement: .primaryAction) {
            Button { actions.perform(.editRecipe) } label: {
              Label(.recipeActionEdit, systemImage: "pencil")
            }
            .accessibilityIdentifier("edit-recipe")
            .help(Text(.recipeActionEdit))
            .disabled(!actions.canPerform(.editRecipe))
          }
        }
    } else if let deleted = libraryModel.displayedDeletedRecipe {
      ContentUnavailableView(.recipeDeletedLabel, systemImage: "trash",
                             description: deleted.recoverableRecipe.map { Text($0.current.title) })
        .accessibilityIdentifier("deleted-recipe-placeholder")
    } else {
      ContentUnavailableView(
        .librarySelectionEmptyTitle,
        systemImage: "book.pages",
        description: Text(.librarySelectionEmptyMessage)
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color("AppBackground"))
    }
  }
}
