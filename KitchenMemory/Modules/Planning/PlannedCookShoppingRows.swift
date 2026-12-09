// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct ShoppingContributionRow: View {
  let item: PlannedCookShoppingRequest
  let apply: (PlannedCookChange) -> Void
  @Environment(\.locale) private var locale
  @State private var editor: Editor?

  enum Editor: String, Identifiable {
    case request, partial
    var id: Self { self }
  }

  var body: some View {
    let formatter = RecipePresentationFormatter(locale: locale)
    VStack(alignment: .leading, spacing: 7) {
      Text(formatter.ingredient(item.ingredient))
      switch item.outstanding {
      case .ingredientRequirement:
        Text(PlanningString.requirement)
      case let .exact(amount):
        Text(formatter.yield(quantity: amount.quantity, unitText: amount.unit))
      case let .wording(text):
        Text(text)
      }
      if item.purchasesNeedReview {
        Label(PlanningString.overlap, systemImage: "exclamationmark.circle")
          .foregroundStyle(.secondary)
      }
      Menu(PlanningString.purchaseActions) {
        Button(PlanningString.bought) { apply(.purchase(item.id, .bought)) }
        Button(PlanningString.partial) { editor = .partial }
        Button(PlanningString.editRequest) { editor = .request }
      }
      .accessibilityHint(Text(formatter.ingredient(item.ingredient)))
    }
    .sheet(item: $editor) { editor in
      PlanningAmountEditor(
        title: editor == .partial ? PlanningString.partial : PlanningString.editRequest,
        ingredient: item.ingredient, initialRequest: editor == .request ? item.requested : nil,
        allowsWording: editor == .request
      ) { amount in
        switch (editor, amount) {
        case let (.partial, .exact(measure)): apply(.purchase(item.id, .partial(measure)))
        case (.request, _): apply(.readiness(item.id, .needToBuy(amount)))
        default: break
        }
      }
    }
    .accessibilityElement(children: .contain)
  }
}

struct PlannedPurchaseRow: View {
  let purchase: PlannedCookPurchase
  let apply: (PlannedCookChange) -> Void
  @Environment(\.locale) private var locale
  @State private var editsPartial = false

  var body: some View {
    let formatter = RecipePresentationFormatter(locale: locale)
    VStack(alignment: .leading, spacing: 7) {
      Text(formatter.ingredient(purchase.ingredient))
      if purchase.hasOverlap { Text(PlanningString.overlap).foregroundStyle(.secondary) }
      if purchase.hasCompetingCorrections {
        Text(PlanningString.correctionConflict).foregroundStyle(.secondary)
        ForEach(Array(purchase.corrections.enumerated()), id: \.offset) { _, kind in purchaseText(kind) }
      } else {
        purchaseText(purchase.current)
      }
      Menu(PlanningString.correct) {
        Button(PlanningString.bought) { apply(.correctPurchase(purchase.id, replacement: .bought)) }
        Button(PlanningString.partial) { editsPartial = true }
        Button(PlanningString.reopen) { apply(.correctPurchase(purchase.id, replacement: nil)) }
      }
      .accessibilityHint(Text(formatter.ingredient(purchase.ingredient)))
    }
    .sheet(isPresented: $editsPartial) {
      PlanningAmountEditor(
        title: PlanningString.partial, ingredient: purchase.ingredient,
        initialRequest: initialPartial, allowsWording: false
      ) { amount in
        if case let .exact(measure) = amount { apply(.correctPurchase(purchase.id, replacement: .partial(measure))) }
      }
    }
    .accessibilityElement(children: .contain)
  }

  private var initialPartial: PlannedCookRequest? {
    if case let .partial(measure)? = purchase.current { .exact(measure) } else { nil }
  }

  @ViewBuilder
  private func purchaseText(_ kind: PlannedCookPurchaseKind?) -> some View {
    switch kind {
    case .bought: Text(PlanningString.bought)
    case let .partial(amount):
      let formatted = RecipePresentationFormatter(locale: locale)
        .yield(quantity: amount.quantity, unitText: amount.unit)
      LabeledContent(PlanningString.partial, value: formatted)
    case nil: Text(PlanningString.reopened).foregroundStyle(.secondary)
    }
  }
}
