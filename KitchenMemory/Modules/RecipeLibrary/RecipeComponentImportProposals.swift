// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct RecipeComponentImportProposals: View {
  let proposals: [RecipeComponentImportProposal]
  let choose: (RecipeComponentImportProposal) -> Void

  var body: some View {
    Section {
      ForEach(proposals) { proposal in
        Button {
          choose(proposal)
        } label: {
          VStack(alignment: .leading) {
            Label {
              if let title = proposal.title {
                Text(verbatim: title)
              } else {
                Text(.recipeComponentImportReview)
              }
            } icon: {
              Image(systemName: "link")
            }
            Text(verbatim: proposal.url.absoluteString)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        .accessibilityHint(Text(.recipeComponentImportReview))
      }
    } header: {
      Text(.recipeComponentImportTitle)
    } footer: {
      Text(.recipeComponentImportExplanation)
    }
  }
}
