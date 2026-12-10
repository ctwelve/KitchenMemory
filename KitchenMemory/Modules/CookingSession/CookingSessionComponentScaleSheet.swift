// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct CookingSessionComponentStartPrompt: Identifiable {
  let id = UUID()
  let command: PendingCookingSessionCommand
  let requests: [RecipeComponentScaleRequest]
  let isParked: Bool
}

extension CookingSessionPresentationModel {
  func presentComponentScales(
    for command: PendingCookingSessionCommand?, requests: [RecipeComponentScaleRequest]
  ) {
    guard let command else { return }
    let isParked = delivery.waitingComponentStarts.contains(command)
    if isParked { issue = .waitingComponentStart(command.sessionID) }
    dismissIssuePresentation()
    componentStart = .init(command: command, requests: requests, isParked: isParked)
  }

  func startWithComponentScales(
    _ prompt: CookingSessionComponentStartPrompt, scales: [RecipeComponentWorkingRatio]
  ) {
    guard componentStart?.id == prompt.id,
          case let .start(sessionID, recipeID, revisionID, date, prior) = prompt.command else { return }
    componentStart = nil
    isShowingIssue = false
    guard !prompt.isParked || delivery.waitingComponentStarts.contains(prompt.command) else { return }
    _ = submitCommand {
      .start(sessionID: sessionID, recipeID: recipeID, revisionID: revisionID, startedAt: date,
             workingRatios: RecipeComponentWorkingRatio.merging(prior, with: scales))
    }
  }

  func cancelComponentStart(_ prompt: CookingSessionComponentStartPrompt) {
    guard componentStart?.id == prompt.id else { return }
    componentStart = nil
    guard prompt.isParked else { return }
    delivery.cancelWaitingComponentStart(prompt.command.sessionID)
    if issue == .waitingComponentStart(prompt.command.sessionID) { issue = nil }
  }
}

struct CookingSessionComponentScaleSheet: View {
  let requests: [RecipeComponentScaleRequest]
  var cancelWaitingStart: (() -> Void)?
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
        ToolbarItem(placement: .cancellationAction) {
          Button(cancelWaitingStart == nil ? .actionCancel : .actionNotNow) { dismiss() }
        }
        if let cancelWaitingStart {
          ToolbarItem(placement: .destructiveAction) {
            Button(.actionCancel, role: .destructive, action: cancelWaitingStart)
          }
        }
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
