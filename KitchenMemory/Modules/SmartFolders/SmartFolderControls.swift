// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct SmartFolderSidebar: View {
  let catalog: SmartFolderCatalog
  let window: SmartFolderWindow
  let select: (SmartFolder) -> Void

  var body: some View {
    Section(.smartFolderSection) {
      if catalog.unavailable {
        Label(.smartFolderUnavailable, systemImage: "exclamationmark.triangle")
      } else {
        ForEach(catalog.folders) { folder in
          Button { select(folder) } label: {
            if let name = folder.firstDefinition?.name {
              Label(name, systemImage: folder.definition == nil ? "exclamationmark.folder" : "folder.badge.gearshape")
            } else {
              Label(.smartFolderUnavailable, systemImage: "exclamationmark.triangle")
            }
          }
          .accessibilityAddTraits(window.id == folder.id ? .isSelected : [])
          .accessibilityIdentifier("smart-folder-" + folder.id.rawValue.uuidString)
        }
      }
    }
  }
}

struct SmartFolderControls: View {
  let catalog: SmartFolderCatalog
  let window: SmartFolderWindow
  let organization: RecipeOrganizationModel
  let locale: Locale
  @Environment(\.organizationHistory) private var history
  @State private var editor: SmartFolderEditorDraft?
  @State private var failed = false

  var body: some View {
    Group {
      if window.id == nil {
        Button(.smartFolderSaveNew, systemImage: "folder.badge.plus") {
          editor = .init(name: "", query: SmartFolderQuery(filter: ordinaryFilter, locale: locale))
        }
        .disabled(history?.ready != true || organization.snapshot == nil)
      } else {
        active
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .sheet(item: $editor) { draft in
      SmartFolderEditor(draft: draft, organization: organization.snapshot, locale: locale,
                        submit: { await submit($0, refreshSelection: true) }, explore: { query in
        if let selected = draft.existing { window.explore(selected, query: query) }
      })
    }
    .alert(.smartFolderUnavailable, isPresented: $failed) {
      Button(.actionCancel, role: .cancel) {}
    } message: { Text(.smartFolderChangeRejected) }
  }

  @ViewBuilder
  private var active: some View {
    if let folder = window.selected(in: catalog) {
      VStack(alignment: .leading, spacing: 8) {
        if let name = folder.firstDefinition?.name { Text(name).font(.headline).accessibilityAddTraits(.isHeader) }
        if let definition = folder.definition,
           let snapshot = organization.snapshot, definition.query.resolution(in: snapshot) == .resolved {
          explorationControls(folder, definition: definition)
        } else {
          Label(reason(for: folder), systemImage: "exclamationmark.triangle")
        }
        if window.working != nil {
          Button(.smartFolderResetExploration) { window.resetExploration() }
        }
        Menu(.smartFolderActions, systemImage: "ellipsis.circle") {
          if !folder.evidenceIncomplete {
            Button(folder.definition == nil ? .smartFolderRepair : .smartFolderUpdate) { edit(folder) }
            if folder.definition != nil {
              Button(.smartFolderSaveNew) { edit(folder, saveAsNew: true) }
            }
            Button(.smartFolderDelete, role: .destructive) {
              Task { _ = await submit(.delete(folder), refreshSelection: false) }
            }
          }
        }
        .disabled(history?.ready != true || organization.snapshot == nil)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      Label(.smartFolderUnavailable, systemImage: "exclamationmark.triangle")
    }
  }

  @ViewBuilder
  private func explorationControls(_ folder: SmartFolder, definition: SmartFolderDefinition) -> some View {
    TextField(.organizationSearch, text: Binding(
      get: { (window.working ?? definition.query).text },
      set: { text in
        var query = window.working ?? definition.query
        query.text = text
        window.explore(folder, query: query)
      }
    ))
    .textFieldStyle(.roundedBorder)
    .accessibilityIdentifier("smart-folder-search")
    Button(.smartFolderExplore) {
      editor = .init(name: definition.name, query: window.working ?? definition.query,
                     existing: window.observed ?? folder, exploration: true)
    }
  }

  private var ordinaryFilter: RecipeOrganizationFilter {
    var filter = organization.filter
    if !organization.preferences.foldersEnabled { filter.location = .all }
    if !organization.preferences.tagsEnabled { filter.tagIDs = []; filter.untagged = false }
    return filter
  }

  private func reason(for folder: SmartFolder) -> LocalizedStringResource {
    guard !folder.evidenceIncomplete, let snapshot = organization.snapshot else { return .smartFolderUnavailable }
    guard let definition = folder.definition else { return .smartFolderCompeting }
    switch definition.query.resolution(in: snapshot) {
    case .resolved: return .smartFolderUnavailable
    case .unsupportedVersion: return .smartFolderUnsupported
    case .missingFolder: return .smartFolderMissingFolder
    case .missingTags: return .smartFolderMissingTags
    }
  }

  private func edit(_ folder: SmartFolder, saveAsNew: Bool = false) {
    if folder.definition == nil { window.resetExploration() }
    let presented = window.observed ?? folder
    let first = folder.firstDefinition
    let query = window.working ?? first?.query ?? SmartFolderQuery(locale: locale)
    editor = .init(name: saveAsNew ? "" : (first?.name ?? ""),
                   query: saveAsNew ? query.forNewFolder(locale: locale) : query,
                   existing: saveAsNew ? nil : presented)
  }

  private func submit(_ command: SmartFolderCommand, refreshSelection: Bool) async -> Bool {
    guard let history, await history.applySmartFolder(command) else { failed = true; return false }
    if refreshSelection { window.resetExploration() }
    return true
  }
}
