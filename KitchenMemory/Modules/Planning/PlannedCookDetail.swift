// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct PlannedCookDetail: View {
  let service: PlannedCooks
  let startDelivery: PlannedCookStartDelivery
  @Environment(\.organizationHistory) private var history
  @Environment(\.storeRefresh) private var storeRefresh
  let id: PlannedCook.ID
  let changed: () -> Void
  let openSession: (CookingSession.ID) -> Bool
  let selectPlan: (PlannedCook.ID) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @State private var plan: PlannedCook?
  @State private var failed = false
  @State private var deleteConsent: PlannedCookDeletionConsent?
  @State private var scales: PlannedCookStartPrompt?
  @State private var componentIssue: RecipeComponentError?
  @State private var startSelectionChanged = false
  @State private var repeatPlanID = PlannedCook.ID()

  var body: some View {
    Group {
      if let plan {
        List {
          sessionSection(plan)
          settings(plan)
          alternativeChoices(plan)
          requirements(plan)
          if !plan.shopping.isEmpty {
            Section(PlanningString.shopping) {
              ForEach(plan.shopping) { item in
                ShoppingContributionRow(planID: plan.id, item: item, apply: submit)
              }
            }
          }
          if !plan.purchases.isEmpty {
            purchaseSection(plan)
          }
          actions(plan)
        }
        .navigationTitle(plan.requirements.recipeTitle)
      } else {
        ContentUnavailableView(PlanningString.planUnavailable, systemImage: "calendar.badge.exclamationmark")
      }
    }
    .task(id: history?.planningRevision) { refresh() }
    .onChange(of: storeRefresh?.revision) { _, _ in refresh() }
    .alert(PlanningString.problem, isPresented: $failed) { Button(.actionDone) {} }
    .alert(.sessionComponentStartPlanChanged, isPresented: $startSelectionChanged) {
      Button(.actionDone) { refresh() }
    }
    .sheet(item: $scales) { prompt in
      CookingSessionComponentScaleSheet(requests: prompt.requests) { values in
        guard scales?.id == prompt.id else { return }
        scales = nil
        deliverStart { try startDelivery.resume(prompt, ratios: values) }
      }
    }
    .confirmationDialog(
      PlanningString.delete,
      isPresented: Binding(get: { deleteConsent != nil }, set: { if !$0 { deleteConsent = nil } }),
      titleVisibility: .visible, presenting: deleteConsent
    ) { consent in
      Button(PlanningString.delete, role: .destructive) { delete(consent) }
      Button(.actionCancel, role: .cancel) {}
    } message: { _ in
      Text(PlanningString.deleteMessage)
    }
  }

  private func sessionSection(_ plan: PlannedCook) -> some View {
    Section {
      if plan.sessionLinks.isEmpty {
        Button(.sessionActionStart, systemImage: "flame") { startCooking() }
          .disabled(plan.isCanceled || !plan.competingRequirements.isEmpty)
        if let componentIssue {
          Text(componentIssue.sessionStartMessage).font(.callout).foregroundStyle(.secondary)
        }
      } else {
        ForEach(plan.sessionLinks) { link in
          Button {
            if !openSession(link.id) { failed = true }
          } label: {
            LabeledContent {
              Text(link.startedAt, format: .dateTime.month().day().hour().minute().second())
            } label: {
              Label(PlanningString.openSession, systemImage: "flame")
            }
          }
        }
        Button(PlanningString.planAgain, systemImage: "calendar.badge.plus") { planAgain() }
          .disabled(!plan.competingRequirements.isEmpty)
      }
    }
  }

}

private extension PlannedCookDetail {
  func startCooking() {
    guard let plan else { return }
    deliverStart { try startDelivery.start(plan) }
  }

  private func deliverStart(_ attempt: () throws -> PlannedCookStartDelivery.Result) {
    componentIssue = nil
    do {
      switch try attempt() {
      case let .started(started):
        plan = started
        changed()
        if started.sessionLinks.count == 1, let session = started.sessionLinks.first, !openSession(session.id) {
          failed = true
        }
      case let .scales(prompt):
        scales = prompt
      }
    } catch let error as RecipeComponentError {
      componentIssue = error
    } catch PlannedCookError.startSelectionChanged {
      startSelectionChanged = true
    } catch {
      refresh()
      failed = true
    }
  }

  private func planAgain() {
    guard let history else { failed = true; return }
    let repeatID = repeatPlanID
    Task {
      guard await history.applyPlanning(.planAgain(source: id, id: repeatID)) else {
        failed = true
        return
      }
      repeatPlanID = .init()
      changed()
      selectPlan(repeatID)
    }
  }

  private func settings(_ plan: PlannedCook) -> some View {
    Section {
      if plan.isCanceled {
        Label(PlanningString.canceled, systemImage: "calendar.badge.minus")
      }
      let selected = plan.requirements.selection
      let yield = selected.scale.map {
        RecipePresentationFormatter(locale: locale)
          .yield(quantity: $0.workingYield, unitText: plan.requirements.authoredYield?.unitText)
      } ?? plan.requirements.authoredYield?.originalText
      if let yield { LabeledContent(PlanningString.yield, value: yield) }
      NavigationLink {
        PlannedCookDateEditor(day: plan.day) { apply(.date($0)) }
      } label: {
        if let day = plan.day, let date = PlanningDate.display(day) {
          LabeledContent { Text(date, format: .dateTime.year().month().day()) } label: {
            Text(PlanningString.date)
          }
        } else {
          Text(plan.hasCompetingDays ? PlanningString.reviewDates : PlanningString.chooseDay)
        }
      }
      NavigationLink {
        PlannedCookSettings(service: service, plan: plan) { result in
          self.plan = result
          changed()
        }
      } label: {
        Text(plan.competingRequirements.isEmpty ? PlanningString.update : PlanningString.reviewRevision)
      }
      .disabled(plan.isCanceled)
      if plan.hasPendingEvidence { Text(PlanningString.pending).foregroundStyle(.secondary) }
    }
  }

  @ViewBuilder
  private func alternativeChoices(_ plan: PlannedCook) -> some View {
    if !plan.alternatives.isEmpty {
      Section(.ingredientChoiceSection) {
        ForEach(plan.alternatives) { group in
          IngredientAlternativeChoiceControl(group: group,
            enabled: !plan.isCanceled && plan.competingRequirements.isEmpty) { option in
            apply(.chooseAlternative(group.id, option))
          }
        }
      }
    }
  }

  private func requirements(_ plan: PlannedCook) -> some View {
    Section {
      ForEach(plan.ingredients) { ingredient in
        PlannedCookIngredientRow(
          row: ingredient, apply: apply,
          canChange: !plan.isCanceled && plan.competingRequirements.isEmpty && ingredient.participatesInRequirements
        )
      }
    } header: {
      Text(PlanningString.readiness)
    } footer: {
      Text(PlanningString.advisory)
    }
  }

  private func purchaseSection(_ plan: PlannedCook) -> some View {
    Section(PlanningString.purchases) {
      ForEach(plan.purchases) { purchase in
        PlannedPurchaseRow(purchase: purchase, apply: apply)
      }
      ForEach(plan.purchaseOverlaps) { group in
        Button(PlanningString.acceptBoth) {
          apply(.acceptOverlappingPurchases(group.id, group.purchaseIDs))
        }
        .accessibilityHint(Text(RecipePresentationFormatter(locale: locale).ingredient(group.ingredient)))
      }
    }
  }

  private func actions(_ plan: PlannedCook) -> some View {
    Section {
      if !plan.isCanceled {
        Button(PlanningString.cancel, role: .destructive) { apply(.cancel) }
      }
      Button(PlanningString.delete, role: .destructive) {
        let consent = PlannedCookDeletionConsent(plan: plan)
        if plan.deletionNeedsConfirmation { deleteConsent = consent } else { delete(consent) }
      }
    }
  }

  private func delete(_ consent: PlannedCookDeletionConsent) {
    guard let history else { failed = true; return }
    Task {
      guard await history.applyPlanning(.delete(consent)) else {
        refresh()
        failed = true
        return
      }
      changed()
      dismiss()
    }
  }

  private func apply(_ change: PlannedCookChange) {
    if resolvesPurchaseConflict(change) {
      do {
        plan = try service.change(change, in: id)
        changed()
      } catch { failed = true }
      return
    }
    submit(.change(id, change))
  }

  private func submit(_ command: PlannedCookHistoryCommand) {
    guard let history else { failed = true; return }
    Task {
      guard await history.applyPlanning(command) else {
        if case .purchase = command {
          refresh()
          failed = true
        }
        return
      }
      refresh()
      changed()
    }
  }

  private func resolvesPurchaseConflict(_ change: PlannedCookChange) -> Bool {
    switch change {
    case .acceptOverlappingPurchases: true
    case let .correctPurchase(purchase, _):
      plan?.purchases.first(where: { $0.id == purchase })?.hasCompetingCorrections == true
    default: false
    }
  }

  private func refresh() {
    do {
      let retained = try service.plan(id: id)
      plan = retained?.isDeleted == false ? retained : nil
    } catch { failed = true }
  }
}
