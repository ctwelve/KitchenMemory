// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct PlannedCookSettings: View {
  let service: PlannedCooks
  @Environment(\.organizationHistory) private var history
  let recipeID: Recipe.ID
  let planID: PlannedCook.ID?
  let applied: (PlannedCook) -> Void
  @Environment(\.locale) private var locale
  @State private var newPlanID = PlannedCook.ID()
  @State private var revisions: [RecipeRevision] = []
  @State private var revisionID: RecipeRevision.ID
  @State private var scaling: RecipeScalingState
  @State private var customYield: Bool
  @State private var date = Date()
  @State private var choosesDay = false
  @State private var failed = false

  init(service: PlannedCooks, initialRevision: RecipeRevision, applied: @escaping (PlannedCook) -> Void) {
    self.service = service
    recipeID = initialRevision.recipeID
    planID = nil
    self.applied = applied
    _revisions = State(initialValue: [initialRevision])
    _revisionID = State(initialValue: initialRevision.id)
    _scaling = State(initialValue: RecipeScalingState(recipeYield: initialRevision.recipeYield))
    _customYield = State(initialValue: false)
  }

  init(service: PlannedCooks, plan: PlannedCook, applied: @escaping (PlannedCook) -> Void) {
    self.service = service
    recipeID = plan.requirements.selection.recipeID
    planID = plan.id
    self.applied = applied
    _revisionID = State(initialValue: plan.requirements.selection.revisionID)
    let scale = plan.requirements.selection.scale
    _scaling = State(initialValue: RecipeScalingState(
      recipeYield: plan.requirements.authoredYield, workingYield: scale?.workingYield, exactScale: scale?.multiplier
    ))
    _customYield = State(initialValue: scale != nil)
  }

  var body: some View {
    Form {
      Picker(PlanningString.revision, selection: $revisionID) {
        ForEach(revisions) { revision in
          LabeledContent(revision.title, value: revision.revisionNumber.formatted(.number.locale(locale)))
            .tag(revision.id)
        }
      }
      .disabled(revisions.isEmpty)
      if !scaling.bases.isEmpty {
        Toggle(PlanningString.chooseYield, isOn: $customYield)
        if customYield {
          RecipeScalingControls(selection: $scaling, context: .plannedCook)
        }
      } else if let text = scaling.recipeYield?.originalText {
        LabeledContent(PlanningString.yield, value: text)
      }
      if planID == nil {
        Toggle(PlanningString.chooseDay, isOn: $choosesDay)
        if choosesDay { DatePicker(PlanningString.date, selection: $date, displayedComponents: .date) }
      }
      Button(planID == nil ? PlanningString.create : PlanningString.update, action: save)
        .disabled(history?.busy != false || revisions.isEmpty || (customYield && scaling.scale == nil))
    }
    .navigationTitle(planID == nil ? PlanningString.planThisRecipe : PlanningString.update)
    .task {
      do {
        revisions = try service.recipeRevisions(for: recipeID)
      } catch { failed = true }
    }
    .onChange(of: revisionID) { _, id in
      if let revision = revisions.first(where: { $0.id == id }) {
        let previousScale = scaling.scale
        scaling = RecipeScalingState(recipeYield: revision.recipeYield)
        if let previousScale,
           let base = scaling.selectedBasis?.quantity,
           let newScale = RecipeScale(baseYield: base, workingYield: previousScale.workingYield) {
          scaling = RecipeScalingState(
            recipeYield: revision.recipeYield, workingYield: newScale.workingYield, exactScale: newScale.multiplier
          )
        }
        if scaling.bases.isEmpty { customYield = false }
      }
    }
    .alert(PlanningString.problem, isPresented: $failed) { Button(.actionDone) {} }
  }

  private func save() {
    guard let history else { failed = true; return }
    let yield: PlannedCookYield = if customYield, let scale = scaling.scale {
      .scaled(base: scale.baseYield, desired: scale.workingYield)
    } else { .asWritten }
    let selection = PlannedCookSelection(recipeID: recipeID, revisionID: revisionID, yield: yield)
    let id = planID ?? newPlanID
    let command: PlannedCookHistoryCommand = if let planID {
      .requirements(planID, selection)
    } else {
      .create(id, selection, choosesDay ? PlanningDate.day(date) : nil)
    }
    Task {
      guard await history.applyPlanning(command) else { return }
      do {
        guard let plan = try service.plan(id: id) else { failed = true; return }
        applied(plan)
        newPlanID = .init()
      } catch { failed = true }
    }
  }
}

struct PlannedCookDateEditor: View {
  let apply: (PlannedCookDay?) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var date: Date

  init(day: PlannedCookDay?, apply: @escaping (PlannedCookDay?) -> Void) {
    self.apply = apply
    _date = State(initialValue: day.flatMap(PlanningDate.display) ?? Date())
  }

  var body: some View {
    Form {
      DatePicker(PlanningString.date, selection: $date, displayedComponents: .date)
      Button(.actionDone) { apply(PlanningDate.day(date)); dismiss() }
      Button(PlanningString.clearDate) { apply(nil); dismiss() }
    }
    .navigationTitle(PlanningString.date)
  }
}
