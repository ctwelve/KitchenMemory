// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

/// Opens the original Plan using its retained link and the scene's Planning destination.
struct OriginalPlannedCookLink: View {
  let sessionID: CookingSession.ID
  @Environment(\.plannedCookLinks) private var links
  @Environment(\.organizationHistory) private var history
  @Environment(\.storeRefresh) private var storeRefresh
  @State private var context: PlannedCookSessionContext?

  var body: some View {
    Group {
      switch context {
      case let .available(id):
        Button(PlanningString.details, systemImage: "calendar") {
          refresh()
          if context == .available(id) { links?.open(id) }
        }
        .accessibilityIdentifier("original-planned-cook")
      case .unavailable:
        Label(PlanningString.planUnavailable, systemImage: "calendar.badge.exclamationmark")
          .foregroundStyle(.secondary)
      case nil:
        EmptyView()
      }
    }
    .task(id: sessionID) { refresh() }
    .onChange(of: history?.planningRevision) { _, _ in refresh() }
    .onChange(of: storeRefresh?.revision) { _, _ in refresh() }
  }

  private func refresh() {
    do {
      context = try links?.service.originalPlan(for: sessionID)
    } catch {
      if context != nil { context = .unavailable }
    }
  }
}
