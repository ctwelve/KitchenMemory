// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct CookingSessionIngredientList: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history
  @State private var measurementPanel: CookingSessionMeasurementPanel?

  private var measurements: CookingSessionMeasurementReading {
    .init(session: session, preference: model.measurementPreference(for: session), locale: locale)
  }

  var body: some View {
    CookingSessionCard(title: .sessionProgressIngredients, symbol: "carrot") {
      if session.snapshot.ingredientSections.isEmpty {
        Text(.sessionProgressEmptyIngredients)
          .foregroundStyle(.secondary)
      } else {
        if session.lifecycle == .active {
          Button {
            measurementPanel = .settings
          } label: {
            Label(.sessionConversionSettings, systemImage: "ruler")
          }
          .accessibilityIdentifier("session-display-units")
          if measurements.shouldOfferSourceDefinition { measurementDefinitionNotice }
        }
        ForEach(Array(session.snapshot.ingredientSections.enumerated()), id: \.offset) { index, section in
          componentHeading(section.componentID, at: index)
          if let title = section.title, !title.isEmpty {
            Text(title)
              .font(.headline)
              .accessibilityAddTraits(.isHeader)
          }
          ForEach(section.ingredients) { ingredient in
            ingredientRow(ingredient)
          }
        }
      }
    }
    .sheet(item: $measurementPanel) { panel in
      CookingSessionMeasurementSheet(model: model, session: session, panel: panel)
    }
  }

  @ViewBuilder private func componentHeading(_ id: SessionComponentGroup.ID?, at index: Int) -> some View {
    let sections = session.snapshot.ingredientSections
    if let id, index == 0 || sections[index - 1].componentID != id,
       let number = session.snapshot.components.firstIndex(where: { $0.id == id }) {
      CookingSessionComponentHeading(group: session.snapshot.components[number], number: number + 1)
    }
  }

  private var measurementDefinitionNotice: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(.sessionConversionDefinitionNotice).font(.callout)
      Button(.sessionConversionChooseDefinition) { measurementPanel = .sourceDefinition }
        .accessibilityIdentifier("session-choose-source-measurement-definition")
      Button(.sessionConversionKeepUnspecified) { model.dismissMeasurementDefinition(in: session) }
        .buttonStyle(.borderless)
    }
  }

  private func ingredientRow(_ ingredient: SessionIngredient) -> some View {
    let state = session.ingredientProgress(for: ingredient.id)
    let isAccounted = state == .accounted
    let reading = measurements.row(for: ingredient)
    return HStack(alignment: .top, spacing: 12) {
      Button {
        model.setIngredient(ingredient.id, to: isAccounted ? .open : .accounted, history: history)
      } label: {
        Image(systemName: isAccounted ? "checkmark.circle.fill" : "circle")
          .font(.title2)
          .foregroundStyle(isAccounted ? Color.accentColor : .secondary)
          .frame(width: 48, height: 48)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .disabled(session.lifecycle != .active || model.delivery.historyInFlight)
      .accessibilityLabel(reading.accessibilityText)
      .accessibilityValue(Text(isAccounted
        ? LocalizedStringResource.sessionProgressIngredientAccounted
        : .sessionProgressIngredientOpen))
      .accessibilityIdentifier("session-ingredient-\(ingredient.id.rawValue.uuidString)")
      VStack(alignment: .leading, spacing: 8) {
        Text(reading.line)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 12)
        if let groupID = ingredient.value.alternative?.groupID,
           let group = session.alternatives.first(where: { $0.id == groupID }),
           group.selectedOptionID != ingredient.value.id {
          Text(.ingredientChoiceInactive).font(.caption).foregroundStyle(.secondary)
        }
        if let companion = reading.companion {
          Text(companion).font(.callout).foregroundStyle(.secondary)
        }
        if canInspectMeasurement(ingredient, result: reading.result) {
          Button {
            measurementPanel = .ingredient(ingredient.id)
          } label: {
            Label(.sessionConversionIngredientDetails, systemImage: "info.circle")
              .font(.caption)
          }
          .buttonStyle(.borderless)
          .accessibilityValue(reading.accessibilityText)
          .accessibilityIdentifier("session-ingredient-measurement-\(ingredient.id.rawValue.uuidString)")
        }
        CookingSessionIngredientScaleGuidance(session: session, ingredient: ingredient)
        CookingSessionTargetNotes(model: model, session: session, target: .ingredient(ingredient.id))
      }
    }
  }

  private func canInspectMeasurement(
    _ ingredient: SessionIngredient, result: IngredientMeasurementConversion.Result
  ) -> Bool {
    if case .converted = result { return true }
    return session.lifecycle == .active && IngredientMeasurementConversion.source(for: ingredient.value) != nil
  }
}

func cookingSessionIngredientValue(
  _ ingredient: SessionIngredient,
  in session: CookingSessionProjection
) -> RecipeIngredient {
  cookingSessionIngredientValue(ingredient, using: session.workingScale)
}

func cookingSessionIngredientValue(
  _ ingredient: SessionIngredient,
  using scale: SessionWorkingScale?
) -> RecipeIngredient {
  guard let quantity = scale?.quantities.first(where: {
    $0.ingredientID == ingredient.id
  })?.quantity else { return ingredient.value }
  var value = ingredient.value
  let quantityChanged = value.quantity != quantity
  value.quantity = quantity
  if quantityChanged, value.presentationMode == .original {
    // The immutable original wording remains in the snapshot. A transient
    // structured presentation is required so a changed amount is not hidden.
    value.presentationMode = .structured
  }
  return value
}

struct CookingSessionInstructionList: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection

  var body: some View {
    CookingSessionCard(title: .sessionProgressInstructions, symbol: "list.number") {
      if session.snapshot.instructionSections.isEmpty {
        Text(.sessionProgressEmptyInstructions)
          .foregroundStyle(.secondary)
      } else {
        ForEach(
          Array(session.snapshot.instructionSections.enumerated()),
          id: \.offset
        ) { sectionIndex, section in
          componentHeading(section.componentID, at: sectionIndex)
          if let title = section.title, !title.isEmpty {
            Text(title)
              .font(.headline)
              .accessibilityAddTraits(.isHeader)
          }
          ForEach(Array(section.steps.enumerated()), id: \.element.id) { stepIndex, instruction in
            CookingSessionInstructionRow(
              model: model, session: session, instruction: instruction,
              number: instructionNumber(sectionIndex: sectionIndex, stepIndex: stepIndex)
            )
          }
        }
      }
    }
  }

  @ViewBuilder private func componentHeading(_ id: SessionComponentGroup.ID?, at index: Int) -> some View {
    let sections = session.snapshot.instructionSections
    if let id, index == 0 || sections[index - 1].componentID != id,
       let number = session.snapshot.components.firstIndex(where: { $0.id == id }) {
      CookingSessionComponentHeading(group: session.snapshot.components[number], number: number + 1)
    }
  }

  private func instructionNumber(sectionIndex: Int, stepIndex: Int) -> Int {
    session.snapshot.instructionSections.prefix(sectionIndex).reduce(0) {
      $0 + $1.steps.count
    } + stepIndex + 1
  }

}

struct CookingSessionComponentHeading: View {
  let group: SessionComponentGroup
  let number: Int

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(.sessionComponentOccurrence(number: number, title: group.title))
        .font(.title3.bold()).accessibilityHeading(.h3)
      LabeledContent(.sessionComponentRequirement, value: group.link.quantity.originalText)
        .font(.callout)
        .foregroundStyle(.secondary)
    }
    .accessibilityIdentifier("session-component-\(group.id.rawValue.uuidString)")
  }
}

struct CookingSessionCard<Content: View>: View {
  let title: LocalizedStringResource
  let symbol: String
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label(title, systemImage: symbol)
        .font(.title2.bold())
        .foregroundStyle(Color("IconMark"))
        .accessibilityHeading(.h2)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(20)
    .background(Color("ContentSurface"), in: .rect(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16)
        .stroke(Color("SubtleBorder"), lineWidth: 1)
    }
  }
}

extension CookingSessionProjection {
  func ingredientProgress(for id: SessionIngredient.ID) -> SessionIngredientProgress {
    guard let value = progress.last(where: { $0.target == .ingredient(id) }) else { return .open }
    guard case let .ingredient(state) = value.state else { return .open }
    return state
  }

  func instructionProgress(for id: SessionInstruction.ID) -> SessionInstructionProgress {
    guard let value = progress.last(where: { $0.target == .instruction(id) }) else { return .open }
    guard case let .instruction(state) = value.state else { return .open }
    return state
  }
}
