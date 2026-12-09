// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI

struct RecipeEquipmentEditorView: View {
  let editor: RecipeEditingModel
  @Environment(\.organizationHistory) private var history

  var body: some View {
    Section(.recipeDetailEquipmentSection) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        EquipmentItemEditor(
          item: editor.equipmentBinding(item),
          edit: { editor.perform($0, history: history) },
          isFirst: index == 0, isLast: index == items.count - 1
        )
        .modifier(EditorGroupSurface(index: index))
      }
      Button(.recipeEditorEquipmentAdd, systemImage: "plus") {
        editor.perform(.addEquipment, history: history)
      }
      .accessibilityIdentifier("add-equipment")
    }
  }

  private var items: [EquipmentItem] { editor.session.equipment ?? [] }
}

private struct EquipmentItemEditor: View {
  @Binding var item: EquipmentItem
  let edit: (RecipeDraftHistoryCommand) -> Void
  let isFirst: Bool
  let isLast: Bool
  @Environment(\.locale) private var locale

  var body: some View {
    EditorDisclosureGroup(
      title: item.originalText.isEmpty && item.name.isEmpty
        ? LocalizedStringResource.recipeEditorEquipmentUntitled.localized(for: locale)
        : (item.originalText.isEmpty ? item.name : item.originalText),
      accessibilityIdentifier: "equipment-editor-\(item.id.rawValue.uuidString)"
    ) {
      EditorTextField(.recipeEditorEquipmentWording, text: $item.originalText, multiline: true)
      EditorTextField(.recipeEditorEquipmentName, text: $item.name)
      QuantityExpressionEditor(
        quantity: $item.quantity,
        availableKinds: [.none, .exact, .range, .approximate, .text],
        accessibilityIdentifier: "equipment-quantity-\(item.id.rawValue.uuidString)",
        edit: { edit(.changeEquipmentQuantity(item.id, $0)) }
      )
      Toggle(isOn: Binding(get: { item.isOptional }, set: { edit(.setEquipmentOptional(item.id, $0)) })) {
        EditorFieldLabel(.fieldOptionalPrompt)
      }
      ViewThatFits(in: .horizontal) {
        HStack { actions }
        VStack(alignment: .leading) { actions }
      }
      .buttonStyle(.borderless)
    }
  }

  @ViewBuilder private var actions: some View {
    Button(.actionMoveUp) { edit(.moveEquipment(item.id, by: -1)) }.disabled(isFirst)
    Button(.actionMoveDown) { edit(.moveEquipment(item.id, by: 1)) }.disabled(isLast)
    Button(.actionDelete, role: .destructive) { edit(.removeEquipment(item.id)) }
  }
}
