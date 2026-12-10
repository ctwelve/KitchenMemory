// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct SmartFolderEditorDraft: Identifiable {
  let id = UUID()
  var name: String
  var query: SmartFolderQuery
  var existing: SmartFolder?
  var exploration = false
}

struct SmartFolderEditor: View {
  @State private var draft: SmartFolderEditorDraft
  let organization: RecipeOrganization?
  let locale: Locale
  let submit: (SmartFolderCommand) async -> Bool
  let explore: (SmartFolderQuery) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var saving = false

  init(draft: SmartFolderEditorDraft, organization: RecipeOrganization?, locale: Locale,
       submit: @escaping (SmartFolderCommand) async -> Bool, explore: @escaping (SmartFolderQuery) -> Void) {
    _draft = State(initialValue: draft)
    self.organization = organization
    self.locale = locale
    self.submit = submit
    self.explore = explore
  }

  var body: some View {
    NavigationStack {
      Form {
        versions
        if !draft.exploration { TextField(.smartFolderName, text: $draft.name) }
        if let organization, draft.query.resolution(in: organization) == .unsupportedVersion {
          Button(.smartFolderReplaceUnsupported) {
            draft.query = SmartFolderQuery(locale: locale)
          }
        } else {
          TextField(.organizationSearch, text: $draft.query.text)
          if let organization {
            folderCriteria(organization)
            tagCriteria(organization)
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(title)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(.actionCancel) { dismiss() }.disabled(saving)
        }
        ToolbarItem(placement: .confirmationAction) {
          if draft.exploration {
            Button(.smartFolderTryFilters) { explore(draft.query); dismiss() }
              .disabled(organization.map { draft.query.resolution(in: $0) } != .resolved)
          } else {
            Button(.smartFolderSave) { if let command { save(command) } }
              .disabled(command == nil || saving)
          }
        }
      }
    }
    .frame(idealWidth: 440, idealHeight: 460)
    .interactiveDismissDisabled(saving)
  }

  private var title: LocalizedStringResource {
    if draft.exploration { return .smartFolderExplore }
    return draft.existing == nil ? .smartFolderSaveNew : .smartFolderUpdate
  }

  private var command: SmartFolderCommand? {
    guard let organization, draft.query.resolution(in: organization) == .resolved,
          let definition = try? SmartFolderDefinition(name: draft.name, query: draft.query) else { return nil }
    if let existing = draft.existing {
      if let current = existing.definition, current.query == definition.query, current.name != definition.name {
        return try? .rename(existing, to: definition.name)
      }
      return .update(existing, to: definition)
    }
    return .create(SmartFolder.ID(rawValue: draft.id), definition)
  }

  @ViewBuilder
  private var versions: some View {
    if let existing = draft.existing, existing.variants.count > 1 {
      Section(.smartFolderCompeting) {
        ForEach(Array(existing.variants.enumerated()), id: \.offset) { _, choice in
          switch choice {
          case .definition(let definition):
            Button(definition.name) { draft.name = definition.name; draft.query = definition.query }
          case .deleted:
            Button(.smartFolderChooseDeletion, role: .destructive) { save(.delete(existing)) }
          }
        }
      }
    }
  }

  private func folderCriteria(_ snapshot: RecipeOrganization) -> some View {
    Picker(.organizationFolders, selection: $draft.query.location) {
      Text(.organizationAll).tag(SmartFolderQuery.Location.all)
      Text(.organizationUnfiled).tag(SmartFolderQuery.Location.unfiled)
      let folders = snapshot.folders.destinations(locale: locale)
      ForEach(folders) { folder in Text(folder.path).tag(SmartFolderQuery.Location.folder(folder.id)) }
      if case .folder(let id) = draft.query.location, !folders.contains(where: { $0.id == id }) {
        let current = snapshot.folders.canonicalFolderID(for: id)
        if let canonical = folders.first(where: { $0.id == current }) {
          Text(canonical.path).tag(draft.query.location)
        } else {
          Text(.smartFolderMissingFolder).tag(draft.query.location)
        }
      }
    }
  }

  private func tagCriteria(_ snapshot: RecipeOrganization) -> some View {
    Section(.organizationTags) {
      Toggle(.organizationUntagged, isOn: $draft.query.untagged)
      ForEach(snapshot.tags.orderedTags(locale: locale)) { tag in
        let matches = draft.query.tagIDs.filter { snapshot.tags.canonicalTagID(for: $0) == tag.id }
        Toggle(tag.displayName, isOn: Binding(get: { !matches.isEmpty }, set: { checked in
          draft.query.tagIDs.removeAll { matches.contains($0) }
          if checked { draft.query.tagIDs.append(tag.id) }
          draft.query.tagIDs.sort { $0.rawValue.uuidString < $1.rawValue.uuidString }
        }))
      }
      if draft.query.tagIDs.contains(where: { snapshot.tags.canonicalTagID(for: $0) == nil }) {
        Button(.smartFolderRemoveMissingTags) {
          draft.query.tagIDs.removeAll { snapshot.tags.canonicalTagID(for: $0) == nil }
        }
      }
    }
  }

  private func save(_ command: SmartFolderCommand) {
    guard !saving else { return }
    saving = true
    Task {
      if await submit(command) { dismiss() }
      saving = false
    }
  }
}
