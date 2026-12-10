// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct RecipeComponentEditorSection: View {
  let editor: RecipeEditingModel
  let library: RecipeLibrary
  let choices: [StoredRecipe]
  @Environment(\.organizationHistory) private var history
  @Environment(\.locale) private var locale
  @State private var sheet: ComponentForm?
  @State private var warning: RecipeComponentIssue?

  var body: some View {
    Section(.recipeComponentsTitle) {
      ForEach(editor.session.components) { link in
        HStack {
          Button {
            sheet = .init(link: link, choices: eligible)
          } label: {
            VStack(alignment: .leading) {
              Text(title(of: link))
              Text(link.quantity.originalText).font(.caption)
            }
          }
          Spacer()
          Button(.recipeComponentRemove, systemImage: "minus.circle", role: .destructive) {
            editor.perform(.removeComponent(link.id), history: history)
          }
          .labelStyle(.iconOnly)
        }
      }
      Button(.recipeComponentAdd, systemImage: "plus") { sheet = .init(link: nil, choices: eligible) }
        .disabled(eligible.isEmpty)
    }
    .disabled(history?.ready != true)
    .sheet(item: $sheet) { form in
      ComponentFormView(form: form, locale: locale, choices: eligible,
                        ingredientCount: editor.session.ingredientSections.count,
                        instructionCount: editor.session.instructionSections.count) {
        apply($0, replacing: form.original)
      }
    }
    .alert(.recipeComponentUnavailable, isPresented: Binding(
      get: { warning != nil }, set: { if !$0 { warning = nil } }
    )) {
      Button(.actionCancel, role: .cancel) {}
    } message: {
      if let warning { RecipeComponentIssueMessage(issue: warning, choices: choices) }
    }
  }

  private var eligible: [StoredRecipe] { choices.filter { $0.id != editor.original?.id } }

  private func title(of link: RecipeComponentLink) -> String {
    choices.first(where: { $0.id == link.recipeID })?.revision.title
      ?? LocalizedStringResource.recipeComponentUnavailable.localized(for: locale)
  }

  private func apply(_ link: RecipeComponentLink, replacing original: RecipeComponentLink?) {
    var links = editor.session.components
    if let original {
      guard let index = links.firstIndex(of: original) else { return }
      links[index] = link
    } else {
      links.append(link)
    }
    let parent = RecipeRevision(recipeID: editor.original?.id ?? .init(rawValue: editor.id),
      revisionNumber: 1, title: editor.session.title, ingredientSections: editor.session.ingredientSections,
      instructionSections: editor.session.instructionSections, components: links)
    warning = library.resolveComponents(in: parent).issues.first { issue in
      if case .workingScaleRequired = issue { return false }
      return true
    }
    guard warning == nil else { return }
    editor.perform(original.map { .editComponent(from: $0, to: link) } ?? .addComponent(link), history: history)
  }
}

private struct ComponentForm: Identifiable {
  let id = UUID()
  let original: RecipeComponentLink?
  var recipeID: Recipe.ID?
  var revisionID: RecipeRevision.ID?
  var wording: String
  var amount: String
  var unit: String
  var ratio: String
  var ingredientPosition: Int?
  var instructionPosition: Int?

  init(link: RecipeComponentLink?, choices: [StoredRecipe]) {
    original = link
    recipeID = link?.recipeID ?? choices.first?.id
    revisionID = link?.revisionID ?? choices.first?.revision.id
    wording = link?.quantity.originalText ?? ""
    amount = Self.numeral(link?.quantity.quantity?.lowerBound)
    unit = link?.quantity.unitText ?? ""
    ratio = Self.numeral(link?.chosenRatio)
    ingredientPosition = link?.ingredientPosition
    instructionPosition = link?.instructionPosition
  }

  private static func numeral(_ amount: RationalQuantity?) -> String {
    guard let amount else { return "" }
    return amount.denominator == 1 ? String(amount.numerator) : "\(amount.numerator)/\(amount.denominator)"
  }

  func updated(locale: Locale) -> RecipeComponentLink? {
    guard let recipeID, let revisionID, !wording.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    let separator = locale.decimalSeparator ?? "."
    let exact = RecipeComponentLink.explicitAmount(amount, decimalSeparator: separator)
    let scale = RecipeComponentLink.explicitAmount(ratio, decimalSeparator: separator)
    guard amount.isEmpty || exact != nil, ratio.isEmpty || scale != nil else { return nil }
    let quantity: QuantityExpression?
    if let original, Self.numeral(original.quantity.quantity?.lowerBound) == amount {
      quantity = original.quantity.quantity
    } else {
      quantity = exact.map { .init(kind: .exact, lowerBound: $0) }
    }
    let authoredUnit = unit.isEmpty && original?.quantity.unitText?.isEmpty != true ? nil : unit
    return RecipeComponentLink(id: original?.id ?? .init(rawValue: id), recipeID: recipeID, revisionID: revisionID,
      quantity: RecipeYield(quantity: quantity, unitText: authoredUnit, originalText: wording),
      chosenRatio: scale, ingredientPosition: ingredientPosition, instructionPosition: instructionPosition)
  }
}

private struct ComponentFormView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var form: ComponentForm
  let locale: Locale
  let choices: [StoredRecipe]
  let ingredientCount: Int
  let instructionCount: Int
  let save: (RecipeComponentLink) -> Void

  init(form: ComponentForm, locale: Locale, choices: [StoredRecipe], ingredientCount: Int, instructionCount: Int,
       save: @escaping (RecipeComponentLink) -> Void) {
    _form = State(initialValue: form)
    self.locale = locale
    self.choices = choices
    self.ingredientCount = ingredientCount
    self.instructionCount = instructionCount
    self.save = save
  }

  var body: some View {
    NavigationStack {
      Form {
        selection
        TextField(.recipeComponentWording, text: $form.wording)
        TextField(.recipeComponentExactAmount, text: $form.amount)
        TextField(.recipeComponentUnit, text: $form.unit)
        TextField(.recipeComponentScale, text: $form.ratio)
        position(.recipeComponentIngredientPosition, selection: $form.ingredientPosition, count: ingredientCount)
        position(.recipeComponentInstructionPosition, selection: $form.instructionPosition, count: instructionCount)
      }
      .formStyle(.grouped)
      .navigationTitle(form.original == nil ? .recipeComponentAdd : .recipeComponentEdit)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(.actionCancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(.recipeComponentApply) {
            guard let link = form.updated(locale: locale) else { return }
            save(link)
            dismiss()
          }
          .disabled(form.updated(locale: locale) == nil)
        }
      }
    }
    .frame(idealWidth: 430, idealHeight: 430)
  }

  private var selection: some View {
    Group {
      Picker(.recipeComponentRecipe, selection: $form.recipeID) {
        if !choices.contains(where: { $0.id == form.recipeID }) {
          Text(.recipeComponentUnavailable).tag(form.recipeID)
        }
        ForEach(choices) { recipe in Text(recipe.revision.title).tag(Optional(recipe.id)) }
      }
      .onChange(of: form.recipeID) { _, id in form.revisionID = choices.first { $0.id == id }?.revision.id }
      if let selected = choices.first(where: { $0.id == form.recipeID }),
         selected.revision.id != form.revisionID {
        Button(.recipeComponentUseCurrentVersion) { form.revisionID = selected.revision.id }
      }
    }
  }

  private func position(_ title: LocalizedStringResource, selection: Binding<Int?>, count: Int) -> some View {
    Picker(title, selection: selection) {
      Text(.recipeComponentAfterSections).tag(nil as Int?)
      ForEach(0..<count, id: \.self) { index in Text((index + 1).formatted()).tag(Optional(index)) }
    }
  }
}
