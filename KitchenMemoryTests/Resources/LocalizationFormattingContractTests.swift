// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class LocalizationFormattingContractTests: XCTestCase {
  func testComparisonSecondsUsesCompletePluralMessagesForExplicitLocales() {
    let examples: [(String, [String])] = [
      ("en-US", ["0 seconds", "1 second", "2 seconds", "1,000,000 seconds"]),
      ("en-GB", ["0 seconds", "1 second", "2 seconds", "1,000,000 seconds"]),
      ("es-ES", ["0 segundos", "1 segundo", "2 segundos", "1.000.000 de segundos"]),
      ("es-MX", ["0 segundos", "1 segundo", "2 segundos", "1,000,000 de segundos"]),
      ("fr-CA", ["0 seconde", "1 seconde", "2 secondes", "1\u{00a0}000\u{00a0}000 de secondes"]),
      ("fr-FR", ["0 seconde", "1 seconde", "2 secondes", "1\u{202f}000\u{202f}000 de secondes"]),
      ("ja-JP", ["0秒", "1秒", "2秒", "1,000,000秒"]),
      ("pt-BR", ["Duração em segundos: 0", "Duração em segundos: 1",
                 "Duração em segundos: 2", "Duração em segundos: 1.000.000",
      ]),
      ("de-DE", ["0 Sekunden", "1 Sekunde", "2 Sekunden", "1.000.000 Sekunden"]),
      ("it-IT", ["0 secondi", "1 secondo", "2 secondi", "1.000.000 di secondi"]),
    ]
    var revision = RecipeRevision(recipeID: Recipe.ID(), revisionNumber: 1, title: "Authored title")
    for (language, expected) in examples {
      let formatter = RecipeComparisonFormatter(locale: Locale(identifier: language))
      for (count, wording) in zip([0, 1, 2, 1_000_000], expected) {
        revision.prepDuration = RecipeDuration(seconds: count)
        XCTAssertEqual(formatter.value(.preparation, revision: revision), wording, language)
        XCTAssertEqual(revision.prepDuration?.seconds, count)
        XCTAssertEqual(revision.title, "Authored title")
      }
    }
  }

  func testFrenchTextCanKeepUSRegionalFormattingWithoutChangingAuthoredData() {
    var revision = RecipeRevision(recipeID: Recipe.ID(), revisionNumber: 1, title: "Tarte")
    revision.prepDuration = RecipeDuration(seconds: 1_000_000)
    let retained = revision
    let frenchInUS = RecipeComparisonFormatter(locale: Locale(identifier: "fr-US"))
    XCTAssertEqual(frenchInUS.value(.preparation, revision: revision), "1,000,000 de secondes")
    XCTAssertEqual(revision, retained)
  }

  func testSampleRemovalConfirmationIncludesCompleteCountSentenceInRequestedLocale() {
    let english = Locale(identifier: "en-US")
    for count in 0...2 {
      let expected = count == 1
        ? "1 untouched sample will be removed."
        : "\(count) untouched samples will be removed."
      XCTAssertTrue(SamplePackRemovalCopy.message(count: count, locale: english).hasSuffix("\n\n" + expected))
    }
    let french = Locale(identifier: "fr-CA")
    let message = SamplePackRemovalCopy.message(count: 2, locale: french)
    XCTAssertNotEqual(message, SamplePackRemovalCopy.message(count: 2, locale: english))
    XCTAssertFalse(message.contains("untouched"))
    XCTAssertFalse(message.contains("%"))
    XCTAssertEqual(message.components(separatedBy: "\n\n").count, 2)
  }

  func testComparisonLocalizesCapturedDateAndPreservesAuthoredUnitsAndEvidence() throws {
    let capturedAt = Date(timeIntervalSince1970: 1_700_000_000)
    let url = try XCTUnwrap(URL(string: "https://example.com/synthetic-recipe"))
    var revision = RecipeRevision(recipeID: Recipe.ID(), revisionNumber: 1, title: "Synthetic recipe")
    revision.sourceCapture = RecipeSourceCapture(kind: .schemaOrgJSONLD, sourceURL: url,
      capturedAt: capturedAt, mediaType: "application/ld+json", payload: Data("{}".utf8),
      blockIndex: 0, objectIndex: 0)
    let ingredient = RecipeIngredient(quantity: QuantityExpression(kind: .exact,
      lowerBound: RationalQuantity(numerator: 3, denominator: 2)), unitText: "tasses", ingredientText: "farine")
    let retained = revision
    var dates: Set<String> = []
    for language in try LocalizationPolicyFixture.load().locales {
      let locale = Locale(identifier: language)
      let comparison = RecipeComparisonFormatter(locale: locale)
      let source = comparison.value(.source, revision: revision)
      let date = capturedAt.formatted(.dateTime.locale(locale))
      XCTAssertTrue(source.contains(date))
      XCTAssertTrue(source.contains(url.absoluteString))
      dates.insert(date)
      XCTAssertTrue(comparison.ingredient(ingredient).contains("tasses"))
      XCTAssertTrue(comparison.ingredient(ingredient).contains("farine"))
      XCTAssertEqual(revision, retained)
      for count in [0, 1, 2, 1_000] {
        let message = RecipeImportConcern.unparsedIngredients(count: count).reviewMessage(locale: locale)
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(message.contains("%"))
      }
      for seconds in [0, 60, 3_600, 7_500] {
        XCTAssertFalse(RecipePresentationFormatter(locale: locale).duration(RecipeDuration(seconds: seconds)).isEmpty)
      }
    }
    XCTAssertGreaterThan(dates.count, 1)
  }

  func testUnrecognizedJapaneseIngredientCanBeEditedSavedReopenedAndCookedVerbatim() throws {
    let locale = Locale(identifier: "ja-JP")
    let app = try AppRuntime.testing(.init(library: .empty, locale: locale))
    let library = app.libraryModel.library
    let known = IngredientLineParser.parse("2 g 塩", locale: locale)
    let original = try library.create(from: RecipeDraft(
      title: "山椒の香り",
      contentLanguage: RecipeContentLanguage(rawValue: "ja-JP"),
      ingredientSections: [IngredientSection(ingredients: [known])],
      instructionSections: [InstructionSection(steps: [InstructionStep(text: "香りを確かめる。")])]
    ))
    let drafts = RecipeDrafts(library: library, store: VolatileRecipeEditingStore())
    let draft = try XCTUnwrap(drafts.begin(original))
    let text = draft.beginIngredientTextEditing()
    let initial = "約２つまみの山椒（好みで）"
    let edited = "約２つまみの山椒（香りを見ながら）"
    XCTAssertTrue(text.replaceCharacters(in: NSRange(location: 0, length: 0), with: initial + "\n",
                                         source: text.document.text, locale: locale))
    XCTAssertTrue(text.replaceCharacters(in: NSRange(location: 0, length: (initial as NSString).length),
                                         with: edited, source: text.document.text, locale: locale))
    XCTAssertTrue(text.completeLines(locale: locale))
    XCTAssertEqual(text.document.lines.first?.source, edited)
    let publication = try XCTUnwrap(drafts.save(draft.id))
    XCTAssertTrue(publication.removedDraft)
    let reopened = SwiftDataRecipeRepository(modelContainer: app.modelContainer)
    let saved = try XCTUnwrap(reopened.recipe(id: publication.recipeID))
    let ingredient = try XCTUnwrap(saved.revision.ingredientSections.first?.ingredients.first)
    XCTAssertEqual(saved.revision.contentLanguage?.rawValue, "ja-JP")
    XCTAssertEqual(ingredient.originalText, edited)
    XCTAssertNil(ingredient.quantity)
    XCTAssertNil(ingredient.unitText)
    let retained = try XCTUnwrap(saved.revision.ingredientSections.first?.ingredients.last)
    XCTAssertEqual(retained.originalText, "2 g 塩")
    XCTAssertEqual(retained.quantity?.lowerBound, RationalQuantity(numerator: 2, denominator: 1))
    XCTAssertEqual(retained.unitText, "g")

    let started = try app.cookingSessions.start(.init(sessionID: CookingSession.ID(), recipeID: saved.recipe.id,
                                                       recipeRevisionID: saved.revision.id, startedAt: Date()))
    guard case let .accepted(session) = started else {
      XCTFail("The unrecognized quantity must not block a Cooking Session")
      return
    }
    let target = try XCTUnwrap(session.snapshot.ingredientSections.first?.ingredients.first)
    XCTAssertEqual(target.sourceIngredientID, ingredient.id)
    XCTAssertEqual(target.value.originalText, edited)
    let value = cookingSessionIngredientValue(target, in: session)
    XCTAssertEqual(RecipePresentationFormatter(locale: locale).ingredient(value), edited)
    XCTAssertEqual(RecipePresentationFormatter(locale: Locale(identifier: "en-US")).ingredient(value), edited)
  }
}
