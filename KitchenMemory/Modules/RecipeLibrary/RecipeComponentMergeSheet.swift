// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeComponentMergeSheet: View {
  let preview: RecipeComponentMergePreview
  let confirm: () -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading) {
      Text(.recipeComponentMergeTitle).font(.headline)
      Text(verbatim: preview.title).font(.title2)
      Text(.recipeComponentMergeMessage)
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          ForEach(preview.parents) { parent in
            VStack(alignment: .leading, spacing: 6) {
              Text(verbatim: parent.title).font(.headline).accessibilityAddTraits(.isHeader)
              ForEach(Array(parent.sources.enumerated()), id: \.offset) { _, source in
                VStack(alignment: .leading) {
                  Text(verbatim: source.title)
                  Text(.recipeComponentMergeVersion(number: source.revisionNumber)).foregroundStyle(.secondary)
                  if !source.quantity.originalText.isEmpty {
                    Text(verbatim: source.quantity.originalText).foregroundStyle(.secondary)
                  }
                  Text(.recipeComponentMergeMultiplier(factor: RecipePresentationFormatter(locale: locale)
                    .rational(source.multiplier))).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
      HStack {
        Spacer()
        Button(.actionCancel) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(.recipeComponentMergeConfirm, role: .destructive, action: confirm)
      }
    }
    .padding()
    #if os(macOS)
    .frame(minWidth: 460, minHeight: 340)
    #endif
  }
}
