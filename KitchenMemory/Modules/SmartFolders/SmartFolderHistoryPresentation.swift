// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import UndoKit

extension OrganizationHistoryPresentation {
  func applySmartFolder(_ command: SmartFolderCommand) async -> Bool {
    await submitHistoryChange { try await history.changeSmartFolder(command) }
  }
}

func smartFolderHistoryActionName(_ payload: HistoryPayload, locale: Locale) -> String? {
  guard payload.family == RecipeOrganizationHistory.smartFolderPresentationFamily, payload.version == 1,
        let value = String(data: payload.data, encoding: .utf8),
        let action = SmartFolderCommand.Action(rawValue: value) else { return nil }
  let resource: LocalizedStringResource = switch action {
  case .create: .smartFolderCreate
  case .rename: .smartFolderRename
  case .update: .smartFolderUpdate
  case .delete: .smartFolderDelete
  }
  return resource.localized(for: locale)
}
