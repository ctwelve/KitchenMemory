// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import KitchenKit
import SwiftUI

struct PlannedCookSheet: View {
  let service: PlannedCooks
  let destination: PlannedCookSheetDestination
  @Environment(\.organizationHistory) private var history
  let openSession: (CookingSession.ID) -> Bool
  @Environment(\.dismiss) private var dismiss
  @State private var path: [PlannedCook.ID] = []
  @State private var plans: [PlannedCook] = []
  @State private var failed = false

  var body: some View {
    NavigationStack(path: $path) {
      root
        .navigationDestination(for: PlannedCook.ID.self) { id in
          PlannedCookDetail(
            service: service, id: id, changed: refresh, openSession: openSession,
            selectPlan: { path = [$0] }
          )
        }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button(.actionDone) { dismiss() } }
        }
    }
    .task(id: history?.planningRevision) { refresh() }
    .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)) { _ in refresh() }
    .alert(PlanningString.problem, isPresented: $failed) { Button(.actionDone) {} }
#if os(macOS)
    .frame(minWidth: 500, minHeight: 560)
#endif
  }

  @ViewBuilder
  private var root: some View {
    switch destination {
    case let .recipe(recipe):
      PlannedCookSettings(service: service, initialRevision: recipe.revision) { plan in
        refresh()
        path.append(plan.id)
      }
    case .plans:
      List {
        ForEach(plans) { plan in
          planRow(plan)
        }
      }
      .overlay {
        if plans.isEmpty { ContentUnavailableView(PlanningString.noPlans, systemImage: "calendar") }
      }
      .navigationTitle(PlanningString.plans)
    case .shopping:
      shopping
    }
  }

  private func planRow(_ plan: PlannedCook) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if plan.sessionLinks.count == 1, let session = plan.sessionLinks.first {
        Button {
          if !openSession(session.id) { failed = true }
        } label: {
          Label(plan.requirements.recipeTitle, systemImage: "flame")
        }
        .buttonStyle(.plain)
        NavigationLink(PlanningString.details, value: plan.id)
      } else {
        NavigationLink(plan.requirements.recipeTitle, value: plan.id)
      }
      if let day = plan.day, let date = PlanningDate.display(day) {
        Text(date, format: .dateTime.year().month().day()).foregroundStyle(.secondary)
      }
      if plan.isCanceled { Text(PlanningString.canceled).foregroundStyle(.secondary) }
    }
  }

  private var shopping: some View {
    let groups = plans.filter { !$0.shopping.isEmpty }
    return List {
      ForEach(groups) { plan in
        Section {
          ForEach(plan.shopping) { item in
            ShoppingContributionRow(item: item) { apply($0, in: plan.id) }
          }
        } header: {
          NavigationLink(plan.requirements.recipeTitle, value: plan.id)
        }
      }
    }
    .overlay {
      if groups.isEmpty { ContentUnavailableView(PlanningString.noShopping, systemImage: "cart") }
    }
    .navigationTitle(PlanningString.shopping)
  }

  private func apply(_ change: PlannedCookChange, in id: PlannedCook.ID) {
    guard let history else { failed = true; return }
    Task {
      if await history.applyPlanning(.change(id, change)) {
        refresh()
      } else { failed = true }
    }
  }

  private func refresh() {
    do {
      plans = try service.reads().compactMap {
        if case let .available(plan) = $0, !plan.isDeleted { return plan }
        return nil
      }
    } catch { failed = true }
  }
}

enum PlanningDate {
  static var calendar: Calendar {
    Calendar(identifier: .gregorian)
  }

  static func day(_ date: Date) -> PlannedCookDay? {
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
    return PlannedCookDay(year: year, month: month, day: day)
  }

  static func display(_ day: PlannedCookDay) -> Date? {
    calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
  }
}
