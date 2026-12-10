// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct CookingSessionComponentStartPrompt: Identifiable {
  let id = UUID()
  let command: PendingCookingSessionCommand
  let requests: [RecipeComponentScaleRequest]
}

extension CookingSessionPresentationModel {
  func presentComponentScales(
    for command: PendingCookingSessionCommand?, requests: [RecipeComponentScaleRequest]
  ) {
    guard let command else { return }
    dismissIssuePresentation()
    componentStart = .init(command: command, requests: requests)
  }

  func startWithComponentScales(
    _ prompt: CookingSessionComponentStartPrompt, scales: [RecipeComponentWorkingRatio]
  ) {
    guard componentStart?.id == prompt.id,
          case let .start(sessionID, recipeID, revisionID, date, prior) = prompt.command else { return }
    componentStart = nil
    isShowingIssue = false
    _ = submitCommand {
      .start(sessionID: sessionID, recipeID: recipeID, revisionID: revisionID, startedAt: date,
             workingRatios: mergeComponentScales(prior, scales))
    }
  }
}

func mergeComponentScales(
  _ previous: [RecipeComponentWorkingRatio]?, _ additions: [RecipeComponentWorkingRatio]
) -> [RecipeComponentWorkingRatio] {
  let replaced = Set(additions.map(\.path))
  return (previous ?? []).filter { !replaced.contains($0.path) } + additions
}

struct CookingSessionComponentScaleSheet: View {
  let requests: [RecipeComponentScaleRequest]
  let confirm: ([RecipeComponentWorkingRatio]) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var choices: [[RecipeComponentLink.ID]: RationalQuantity] = [:]

  private var ratios: [RecipeComponentWorkingRatio] {
    requests.compactMap { request in
      guard let value = choices[request.path]?.normalized, value.numerator > 0 else { return nil }
      return .init(path: request.path, multiplier: value)
    }
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text(.sessionComponentStartScale)
          ForEach(requests) { request in
            component(request)
          }
        }
        .padding(24)
      }
      .navigationTitle(.sessionComponentStartMultiplier)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(.sessionActionStart) { confirm(ratios) }
            .disabled(ratios.count != requests.count)
        }
      }
    }
    .frame(minWidth: 280, minHeight: 280)
  }

  private func component(_ request: RecipeComponentScaleRequest) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(.sessionComponentOccurrence(number: request.number, title: request.title))
        .font(.headline).accessibilityHeading(.h3)
      LabeledContent(.sessionComponentRequirement, value: request.requirement.originalText)
      if let yield = request.authoredYield {
        LabeledContent(.recipeMetadataYield, value: yield.originalText)
      }
      RationalQuantityEditor(.sessionComponentStartMultiplier, quantity: Binding(
        get: { choices[request.path] ?? .init(numerator: 0) },
        set: { choices[request.path] = $0 }
      ), accessibilityIdentifier: "session-component-working-scale-\(request.number)")
    }
  }
}
