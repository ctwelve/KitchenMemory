// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import XCTest

@MainActor
final class RecipeComponentSectionEditingTests: XCTestCase {
  func testRemovingInstructionSectionsKeepsExplicitComponentPlacementSaveable() async throws {
    let amount = RecipeYield(quantity: .init(kind: .exact, lowerBound: .init(numerator: 1)),
      unitText: "cup", originalText: "1 cup")
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Sauce", recipeYield: amount))
    defer { fixture.removeFiles() }
    let source = try XCTUnwrap(fixture.recipes.recipe(id: fixture.recipeID))
    let library = fixture.makeDraftLibrary()
    let sections = [
      InstructionSection(title: "Prep", steps: [InstructionStep(text: "Chop the vegetables.")]),
      InstructionSection(title: "Cook", steps: [InstructionStep(text: "Simmer the vegetables.")]),
      InstructionSection(title: "Serve", steps: [InstructionStep(text: "Serve hot.")]),
    ]
    let link = RecipeComponentLink(recipeID: source.id, revisionID: source.revision.id,
      quantity: amount, instructionPosition: 2)
    let ingredients = IngredientSection(ingredients: [RecipeIngredient(originalText: "vegetables")])
    let parent = try library.create(from: RecipeDraft(title: "Vegetables with sauce",
      ingredientSections: [ingredients], instructionSections: sections, components: [link]))
    let drafts = RecipeDrafts(library: library, store: fixture.draftStore)
    let draft = try XCTUnwrap(drafts.begin(parent))
    let history = try await fixture.openDraftHistory(drafts)

    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id,
      command: .removeInstructionSection(sections[0].id)))
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id,
      command: .removeInstructionSection(sections[1].id)))
    let publication = await drafts.save(draft.id, history: history)
    await history.close()

    XCTAssertEqual(publication?.recipeID, parent.id)
    let revision = try XCTUnwrap(fixture.recipes.recipe(id: parent.id)?.revision)
    XCTAssertEqual(revision.instructionSections.map(\.title), ["Serve"])
    XCTAssertEqual(revision.instructionSections.flatMap(\.steps).map(\.text), ["Serve hot."])
    var expected = link
    expected.instructionPosition = 0
    XCTAssertEqual(revision.components, [expected])
  }

  func testSaveKeepsComponentPlacementWhenItDropsEmptyUntitledSections() async throws {
    let amount = RecipeYield(quantity: .init(kind: .exact, lowerBound: .init(numerator: 1)),
      unitText: "cup", originalText: "1 cup")
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Sauce", recipeYield: amount))
    defer { fixture.removeFiles() }
    let sauce = try XCTUnwrap(fixture.recipes.recipe(id: fixture.recipeID))
    let library = fixture.makeDraftLibrary()
    let onion = RecipeIngredient(originalText: "onion")
    let carrot = RecipeIngredient(originalText: "carrot")
    let ingredients = [
      IngredientSection(ingredients: [onion]),
      IngredientSection(ingredients: [carrot]),
      IngredientSection(title: "Seasoning", ingredients: [RecipeIngredient(originalText: "salt")]),
    ]
    let removedStep = InstructionStep(text: "Garnish before serving.")
    let instructions = [
      InstructionSection(title: "Cook", steps: [InstructionStep(text: "Simmer the sauce.")]),
      InstructionSection(steps: [removedStep]),
    ]
    let link = RecipeComponentLink(recipeID: sauce.id, revisionID: sauce.revision.id,
      quantity: amount, ingredientPosition: 2, instructionPosition: 1)
    let drafts = RecipeDrafts(library: library, store: fixture.draftStore)
    let candidate = RecipeImportOption(id: .init(blockIndex: 0, objectIndex: 0),
      draft: RecipeDraft(title: "Soup", ingredientSections: ingredients, instructionSections: instructions),
      concerns: [])
    let draft = try XCTUnwrap(drafts.review(candidate))
    XCTAssertTrue(drafts.accept(draft.id))
    let history = try await fixture.openDraftHistory(drafts)
    let step = try XCTUnwrap(draft.session.instructionSections.last?.steps.first)

    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .addComponent(link)))
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .removeIngredient(onion.id)))
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .removeIngredient(carrot.id)))
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .removeInstructionStep(step.id)))
    let publication = await drafts.save(draft.id, history: history)
    await history.close()

    let saved = try XCTUnwrap(publication)
    let revision = try XCTUnwrap(fixture.recipes.recipe(id: saved.recipeID)?.revision)
    XCTAssertEqual(revision.ingredientSections.map(\.title), ["Seasoning"])
    XCTAssertEqual(revision.instructionSections.map(\.title), ["Cook"])
    var expected = link
    expected.ingredientPosition = 0
    expected.instructionPosition = nil
    XCTAssertEqual(revision.components, [expected])
  }

  func testNativeHeadingRemovalAndGroupedUndoKeepComponentPlacementSaveable() async throws {
    let amount = RecipeYield(quantity: .init(kind: .exact, lowerBound: .init(numerator: 1)),
      unitText: "cup", originalText: "1 cup")
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Sauce", recipeYield: amount))
    defer { fixture.removeFiles() }
    let sauce = try XCTUnwrap(fixture.recipes.recipe(id: fixture.recipeID))
    let library = fixture.makeDraftLibrary()
    let ingredients = [
      IngredientSection(title: "Prep", ingredients: [RecipeIngredient(originalText: "onion")]),
      IngredientSection(title: "Seasoning", ingredients: [RecipeIngredient(originalText: "pepper")]),
      IngredientSection(title: "Finish", ingredients: [RecipeIngredient(originalText: "carrot")]),
      IngredientSection(title: "Serve", ingredients: [RecipeIngredient(originalText: "salt")]),
    ]
    let link = RecipeComponentLink(recipeID: sauce.id, revisionID: sauce.revision.id,
      quantity: amount, ingredientPosition: 2)
    let parent = try library.create(from: RecipeDraft(title: "Soup", ingredientSections: ingredients,
      components: [link]))
    let drafts = RecipeDrafts(library: library, store: fixture.draftStore)
    let draft = try XCTUnwrap(drafts.begin(parent))
    let history = try await fixture.openDraftHistory(drafts)
    let editor = draft.beginIngredientTextEditing()
    let original = editor.document.text

    let firstDeletion = (original as NSString).range(of: "# Seasoning").location
    XCTAssertTrue(editor.replaceCharacters(in: NSRange(location: 0, length: firstDeletion),
      with: "", source: original))
    let remaining = editor.document.text
    let secondDeletion = (remaining as NSString).range(of: "# Serve").location
    XCTAssertTrue(editor.replaceCharacters(in: NSRange(location: 0, length: secondDeletion),
      with: "", source: remaining))
    let edited = editor.document.text
    var expected = link
    expected.ingredientPosition = 0
    XCTAssertEqual(draft.session.components, [expected])

    XCTAssertTrue(editor.observeNativeUndo(text: original, redoing: false))
    XCTAssertEqual(draft.session.components, [link])
    XCTAssertTrue(editor.observeNativeUndo(text: edited, redoing: true))
    XCTAssertEqual(draft.session.components, [expected])
    let publication = await drafts.save(draft.id, history: history)
    await history.close()

    XCTAssertEqual(publication?.recipeID, parent.id)
    let revision = try XCTUnwrap(fixture.recipes.recipe(id: parent.id)?.revision)
    XCTAssertEqual(revision.ingredientSections.map(\.title), ["Serve"])
    XCTAssertEqual(revision.components, [expected])
  }

  func testNativeHeadingUndoPreservesLaterComponentEditsAndExplicitPlacement() async throws {
    let amount = RecipeYield(quantity: .init(kind: .exact, lowerBound: .init(numerator: 1)),
      unitText: "cup", originalText: "1 cup")
    let fixture = try HistoryFixture(draft: RecipeDraft(title: "Sauce", recipeYield: amount))
    defer { fixture.removeFiles() }
    let sauce = try XCTUnwrap(fixture.recipes.recipe(id: fixture.recipeID))
    let library = fixture.makeDraftLibrary()
    let revised = try library.revise(recipeID: sauce.id, from: RecipeDraft(title: "New sauce", recipeYield: amount))
    let ingredients = [
      IngredientSection(title: "Prep", ingredients: [RecipeIngredient(originalText: "onion")]),
      IngredientSection(title: "Garnish", ingredients: [RecipeIngredient(originalText: "parsley")]),
      IngredientSection(title: "Seasoning", ingredients: [RecipeIngredient(originalText: "salt")]),
      IngredientSection(title: "Serve", ingredients: [RecipeIngredient(originalText: "lemon")]),
    ]
    let first = RecipeComponentLink(recipeID: sauce.id, revisionID: sauce.revision.id,
      quantity: amount, ingredientPosition: 1)
    let second = RecipeComponentLink(recipeID: sauce.id, revisionID: sauce.revision.id,
      quantity: amount, ingredientPosition: 1)
    let instructions = InstructionSection(title: "Cook", steps: [InstructionStep(text: "Simmer.")])
    let parent = try library.create(from: RecipeDraft(title: "Soup", ingredientSections: ingredients,
      instructionSections: [instructions], components: [first, second]))
    let drafts = RecipeDrafts(library: library, store: fixture.draftStore)
    let draft = try XCTUnwrap(drafts.begin(parent))
    let history = try await fixture.openDraftHistory(drafts)
    let editor = draft.beginIngredientTextEditing()
    let original = editor.document.text

    let start = (original as NSString).range(of: "# Garnish").location
    let end = (original as NSString).range(of: "# Seasoning").location
    XCTAssertTrue(editor.replaceCharacters(in: NSRange(location: start, length: end - start),
      with: "", source: original))
    var repinned = first
    repinned.revisionID = revised.revision.id
    repinned.quantity = RecipeYield(quantity: .init(kind: .exact, lowerBound: .init(numerator: 2)),
      unitText: "cup", originalText: "2 cups")
    repinned.instructionPosition = 0
    var repositioned = second
    repositioned.ingredientPosition = 2
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .editComponent(from: first,
      to: repinned)))
    assertOrganizationHistoryAccepted(try await history.editDraft(draft.id, command: .editComponent(from: second,
      to: repositioned)))

    XCTAssertTrue(editor.observeNativeUndo(text: original, redoing: false))
    repositioned.ingredientPosition = 3
    XCTAssertEqual(draft.session.components, [repinned, repositioned])
    let publication = await drafts.save(draft.id, history: history)
    await history.close()

    XCTAssertEqual(publication?.recipeID, parent.id)
    XCTAssertEqual(try fixture.recipes.recipe(id: parent.id)?.revision.components, [repinned, repositioned])
  }
}
