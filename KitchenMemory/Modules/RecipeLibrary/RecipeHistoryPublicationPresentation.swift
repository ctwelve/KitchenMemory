// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

extension OrganizationHistoryPresentation {
  func publishDraft(_ id: UUID, drafts: RecipeDrafts) async -> RecipeDrafts.Publication? {
    guard await openForOwnerWork(), await waitForAdmittedDraftCommands() else { return nil }
    guard available, history.scope != nil, !busy else { failed = true; return nil }
    busy = true
    defer { busy = false; refresh() }
    if let origin = drafts.pendingPublicationScope(for: id), origin != history.scope {
      do {
        if try await proveRecipeSceneRetired(origin) {
          while await waitForOwnerAdmission() {
            if nativeOwnerIsAdmitted, !Task.isCancelled {
              return drafts.finishSaveFromRetiredScene(id, history: history, retiredScope: origin)
            }
          }
          return nil
        }
      } catch {
        failed = true
        return nil
      }
    }
    while await waitForOwnerAdmission() {
      if nativeOwnerIsAdmitted, !Task.isCancelled { return await drafts.save(id, history: history) }
    }
    return nil
  }

  func submitDisposition(_ request: RecipeDispositionRequest, library: RecipeLibrary) async -> Bool {
    guard await openForOwnerWork(), await waitForAdmittedDraftCommands() else { return false }
    guard available, !busy else { failed = true; return false }
    busy = true
    defer { busy = false; refresh() }
    do {
      let result: HistorySubmissionResult
      switch request {
      case let .delete(command):
        result = try await (history.isPending(command)
          ? history.retryPending() ?? .rejected : history.delete(command))
        if case .accepted = result { return true }
        if case .rejected = result { return try library.deletionAlreadyTookEffect(command) }
      case let .restore(command):
        result = try await (history.isPending(command)
          ? history.retryPending() ?? .rejected : history.restore(command))
        if case .accepted = result { return true }
        if case .rejected = result { return try library.restorationAlreadyTookEffect(command) }
      }
      receive(result)
    } catch {
      failed = true
    }
    return false
  }
}
