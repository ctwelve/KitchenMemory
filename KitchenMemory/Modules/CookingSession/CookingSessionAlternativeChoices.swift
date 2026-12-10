// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

struct CookingSessionAlternativeChoices: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  @Environment(\.organizationHistory) private var history
  @Environment(\.locale) private var locale

  var body: some View {
    let choices = ordered(session.alternatives)
    if !choices.isEmpty {
      CookingSessionCard(title: .ingredientChoiceSection, symbol: "arrow.triangle.branch") {
        ForEach(choices) { group in
          if let number = componentPosition(for: group.id) {
            CookingSessionComponentHeading(group: session.snapshot.components[number], number: number + 1)
          }
          IngredientAlternativeChoiceControl(
            group: group, enabled: canChoose(group.id), optionText: describe
          ) { option in
            model.chooseAlternative(option, in: group.id, history: history)
          }
        }
        if let frontier = session.alternativeResolutionFrontier, case let .workingScale(_, candidates) = frontier {
          ForEach(Array(candidates.enumerated()), id: \.offset) { _, candidate in
            version(candidate, from: frontier)
          }
        }
        ForEach(session.alternativeMismatches) { ingredient in
          mismatch(ingredient)
        }
      }
    }
  }

  private var isCurrentAndActive: Bool {
    session.lifecycle == .active && model.currentSessionID == session.id
  }

  private func canChoose(_ group: IngredientAlternative.ID) -> Bool {
    isCurrentAndActive && session.canChooseAlternative(in: group)
  }

  private var ingredients: [SessionIngredient] {
    session.snapshot.ingredientSections.flatMap(\.ingredients)
  }

  private func ordered(_ choices: [IngredientAlternativeOptions]) -> [IngredientAlternativeOptions] {
    let byID = Dictionary(uniqueKeysWithValues: choices.map { ($0.id, $0) })
    var seen: Set<IngredientAlternative.ID> = []
    return ingredients.compactMap { row in
      guard let group = row.value.alternative?.groupID, seen.insert(group).inserted else { return nil }
      return byID[group]
    }
  }

  private func componentPosition(for group: IngredientAlternative.ID) -> Int? {
    guard let id = ingredients.first(where: { $0.value.alternative?.groupID == group })?.componentID
    else { return nil }
    return session.snapshot.components.firstIndex { $0.id == id }
  }

  private func describe(_ authored: RecipeIngredient) -> String {
    describe(authored, using: session.workingScale)
  }

  private func describe(_ authored: RecipeIngredient, using scale: SessionWorkingScale?) -> String {
    let row = ingredients.first { $0.value.id == authored.id }
    let ingredient = row.map { cookingSessionIngredientValue($0, using: scale) } ?? authored
    return RecipePresentationFormatter(locale: locale).ingredient(ingredient)
  }

  private func version(_ candidate: SessionWorkingScale, from frontier: SessionConflict) -> some View {
    Button {
      model.keepAlternativeVersion(candidate, from: frontier)
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        Text(.ingredientChoiceKeepVersion).font(.headline)
        let formatter = RecipePresentationFormatter(locale: locale)
        if let factor = candidate.exactScale {
          Text(.sessionScaleFactor(factor: formatter.rational(factor) + "×"))
        }
        if let yield = candidate.workingYield, let amount = yield.quantity?.lowerBound {
          Text(formatter.yield(quantity: amount, unitText: yield.unitText))
        }
        ForEach(ordered(session.alternatives(for: candidate))) { group in
          if let number = componentPosition(for: group.id) {
            Text(.sessionComponentOccurrence(number: number + 1, title: session.snapshot.components[number].title))
          }
          IngredientAlternativeChoiceControl(group: group, enabled: false, optionText: {
            describe($0, using: candidate)
          }, choose: { _ in })
        }
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
    .buttonStyle(.bordered)
    .disabled(!isCurrentAndActive)
  }

  private func mismatch(_ ingredient: SessionIngredient) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Label(.ingredientChoiceMismatch, systemImage: "exclamationmark.circle")
      if let group = ingredient.value.alternative?.groupID, let number = componentPosition(for: group) {
        Text(.sessionComponentOccurrence(number: number + 1, title: session.snapshot.components[number].title))
          .font(.headline)
      }
      Text(describe(ingredient.value))
      if let group = ingredient.value.alternative?.groupID, canChoose(group) {
        Button(.ingredientChoiceKeepPrior) {
          model.chooseAlternative(ingredient.value.id, in: group, history: history)
        }
      }
      if isCurrentAndActive {
        Button(.ingredientChoiceReopenPrior) {
          model.setIngredient(ingredient.id, to: .open, history: history)
        }
      }
    }
    .accessibilityElement(children: .contain)
  }
}
