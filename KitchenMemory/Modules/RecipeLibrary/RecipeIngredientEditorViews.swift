// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct IngredientSectionEditor: View {
  @Bindable var editor: RecipeEditingModel
  let section: IngredientSection
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history

  var body: some View {
    EditorDisclosureGroup(
      title: section.title
        ?? LocalizedStringResource.recipeEditorIngredientSectionFallbackTitle.localized(for: locale),
      accessibilityIdentifier: "ingredient-editor-section-\(section.id.rawValue.uuidString)"
    ) {
      EditorTextField(.recipeEditorSectionNameField, text: titleBinding, prompt: .fieldOptionalPrompt)
      ForEach(Array(section.ingredients.enumerated()), id: \.element.id) { index, ingredient in
        IngredientEditor(editor: editor, ingredient: editor.ingredientBinding(ingredient))
        .modifier(EditorGroupSurface(index: index, level: .item))
      }
      Button(.recipeEditorIngredientsActionAdd, systemImage: "plus") {
        editor.perform(.addIngredient(section.id), history: history)
      }
        .accessibilityIdentifier("add-ingredient-\(section.id.rawValue.uuidString)")
      HStack {
        Button(.actionMoveUp) { editor.perform(.moveIngredientSection(section.id, by: -1), history: history) }
        Button(.actionMoveDown) { editor.perform(.moveIngredientSection(section.id, by: 1), history: history) }
        Spacer()
        Button(.actionDeleteSection, role: .destructive) {
          editor.perform(.removeIngredientSection(section.id), history: history)
        }
      }
      .buttonStyle(.borderless)
    }
  }
  private var titleBinding: Binding<String> {
    Binding(
      get: { editor.session.ingredientSections.first(where: { $0.id == section.id })?.title ?? "" },
      set: { editor.draft.renameIngredientSection(section.id, to: $0) }
    )
  }
}

struct IngredientEditor: View {
  let editor: RecipeEditingModel
  @Binding var ingredient: RecipeIngredient
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history
  var body: some View {
    EditorDisclosureGroup(
      title: !ingredient.hasMeaningfulDisplayContent
        ? LocalizedStringResource.recipeEditorIngredientFallbackTitle.localized(for: locale)
        : RecipePresentationFormatter(locale: locale).ingredient(ingredient),
      accessibilityIdentifier: "ingredient-editor-row-\(ingredient.id.rawValue.uuidString)"
    ) {
      LabeledContent {
        Text(
          ingredient.originalText.isEmpty
            ? LocalizedStringResource.valueNotAvailable.localized(for: locale)
            : ingredient.originalText
        )
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
      } label: {
        EditorFieldLabel(.recipeEditorIngredientOriginalWordingField)
      }
      Picker(selection: control(\.presentationMode, choice: RecipeDraftIngredientChoice.presentation)) {
        ForEach(RecipeIngredient.PresentationMode.allCases, id: \.self) {
          Text($0.label).tag($0)
        }
      } label: {
        EditorFieldLabel(.recipeEditorIngredientPresentationField)
      }
      if ingredient.presentationMode == .custom {
        EditorTextField(
          .recipeEditorIngredientCustomTextField,
          text: optionalBinding(\.customDisplayText),
          multiline: true
        )
      }
      EditorTextField(.recipeEditorIngredientNameField, text: optionalBinding(\.ingredientText))
      IngredientQuantityEditor(quantity: $ingredient.quantity, package: $ingredient.package, edit: precision)
      EditorTextField(.recipeEditorIngredientUnitField, text: optionalBinding(\.unitText))
      EditorTextField(
        .recipeEditorIngredientPreparationField,
        text: optionalBinding(\.preparation),
        multiline: true
      )
      EditorTextField(.recipeEditorIngredientNoteField, text: optionalBinding(\.note), multiline: true)
      IngredientAlternativeMenu(row: ingredient, rows: editor.session.ingredientSections.flatMap(\.ingredients)) {
        editor.perform($0, history: history)
      }
      Toggle(isOn: control(\.isOptional, choice: RecipeDraftIngredientChoice.optional)) {
        EditorFieldLabel(.fieldOptionalPrompt)
      }
      Picker(selection: control(\.scalingBehavior, choice: RecipeDraftIngredientChoice.scaling)) {
        ForEach(RecipeIngredient.ScalingBehavior.allCases, id: \.self) { Text($0.label).tag($0) }
      } label: {
        EditorFieldLabel(.recipeEditorIngredientScalingField)
      }
      HStack {
        Button(.actionMoveUp) { editor.perform(.moveIngredient(ingredient.id, by: -1), history: history) }
        Button(.actionMoveDown) { editor.perform(.moveIngredient(ingredient.id, by: 1), history: history) }
        Spacer()
        Button(.actionDelete, role: .destructive) { editor.perform(.removeIngredient(ingredient.id), history: history) }
      }
      .buttonStyle(.borderless)
    }
  }

  private func precision(_ choice: RecipeDraftIngredientChoice) {
    editor.perform(.ingredientPrecision(ingredient.id, choice), history: history)
  }

  private func control<Value>(_ path: KeyPath<RecipeIngredient, Value>,
                              choice: @escaping (Value) -> RecipeDraftIngredientChoice) -> Binding<Value> {
    Binding(get: { ingredient[keyPath: path] }, set: { precision(choice($0)) })
  }
  private func optionalBinding(_ keyPath: WritableKeyPath<RecipeIngredient, String?>) -> Binding<String> {
    Binding(
      get: { ingredient[keyPath: keyPath] ?? "" },
      set: { ingredient[keyPath: keyPath] = $0 }
    )
  }
}

private extension RecipeIngredient.ScalingBehavior {
  static var allCases: [Self] { [.linear, .fixed, .manualReview] }
  var label: LocalizedStringResource {
    switch self {
    case .linear: .recipeIngredientScalingLinear
    case .fixed: .recipeIngredientScalingFixed
    case .manualReview: .recipeIngredientScalingManualReview
    }
  }
}
private extension RecipeIngredient.PresentationMode {
  var label: LocalizedStringResource {
    switch self {
    case .structured: .recipeIngredientPresentationStructured
    case .original: .recipeSourceKindOriginal
    case .custom: .recipeIngredientPresentationCustom
    }
  }
}
