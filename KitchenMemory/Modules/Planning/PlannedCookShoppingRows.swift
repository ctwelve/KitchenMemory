// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct ShoppingContributionRow: View {
  let planID: PlannedCook.ID
  let item: PlannedCookShoppingRequest
  let apply: (PlannedCookHistoryCommand) -> Void
  @Environment(\.locale) private var locale
  @State private var editor: Editor?

  private struct Editor: Identifiable {
    enum Kind: Hashable { case request, partial }
    let kind: Kind
    let item: PlannedCookShoppingRequest
    var id: Kind { kind }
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
        Button(PlanningString.bought) { apply(.purchase(planID, request: item, kind: .bought)) }
        Button(PlanningString.partial) { editor = .init(kind: .partial, item: item) }
        Button(PlanningString.editRequest) { editor = .init(kind: .request, item: item) }
      }
      .accessibilityHint(Text(formatter.ingredient(item.ingredient)))
    }
    .sheet(item: $editor) { editor in
      PlanningAmountEditor(
        title: editor.kind == .partial ? PlanningString.partial : PlanningString.editRequest,
        ingredient: editor.item.ingredient, initialRequest: editor.kind == .request ? editor.item.requested : nil,
        allowsWording: editor.kind == .request
      ) { amount in
        switch (editor.kind, amount) {
        case let (.partial, .exact(measure)):
          apply(.purchase(planID, request: editor.item, kind: .partial(measure)))
        case (.request, _): apply(.change(planID, .readiness(editor.item.id, .needToBuy(amount))))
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
