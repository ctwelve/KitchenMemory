// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenMemory
import KitchenKit
import XCTest

@MainActor
final class SampleRecipeCatalogTests: XCTestCase {
    func testTunaNoodleHotdishRoundTripsThroughSwiftData() throws {
        let kitchen = Kitchen(name: "Test Kitchen")
        let manifest = try SampleRecipeCatalog.loadManifest()
        let family = try XCTUnwrap(manifest.recipes.first)
        let reference = try XCTUnwrap(family.variant(preferredLanguages: ["en"]))
        let document = try SampleRecipeCatalog.loadRecipe(reference)
        let sample = try document.materialize(in: kitchen.id)
        let repository = SwiftDataRecipeRepository(
            modelContainer: try KitchenMemorySchema.makeContainer(inMemory: true)
        )

        try repository.save(kitchen)
        try repository.save(recipe: sample.recipe, revision: sample.revision)

        XCTAssertEqual(try repository.kitchen(id: kitchen.id), kitchen)
        let stored = try XCTUnwrap(repository.recipe(id: sample.recipe.id))
        XCTAssertEqual(stored.recipe, sample.recipe)
        XCTAssertEqual(stored.revision, sample.revision)
    }

    func testManifestLoadsFromAssetCatalog() throws {
        let manifest = try SampleRecipeCatalog.loadManifest()

        XCTAssertEqual(manifest.name, "Kitchen Memory Samples")
        XCTAssertEqual(manifest.formatVersion, 2)
        XCTAssertEqual(
            manifest.recipes.compactMap { $0.variant(preferredLanguages: ["en-US"])?.dataAssetName },
            [
                "TunaNoodleHotdishRecipe-en-US",
                "DirtyFriedRiceRecipe-en-US",
                "RedEngineRecipe-en-US",
            ]
        )
        XCTAssertTrue(manifest.recipes.flatMap(\.variants).allSatisfy {
            $0.dataAssetName.hasSuffix("-\($0.localeIdentifier)")
        })
    }

    func testTunaNoodleHotdishUsesFullRecipeContentAndDestinationKitchen() throws {
        let reference = try XCTUnwrap(SampleRecipeCatalog.loadManifest().recipes.first)
        let document = try SampleRecipeCatalog.loadRecipe(
            try XCTUnwrap(reference.variant(preferredLanguages: ["en-US"]))
        )
        let destinationKitchenID = Kitchen.ID()
        let materialization = try document.materialize(in: destinationKitchenID)

        XCTAssertEqual(materialization.recipe.kitchenID, destinationKitchenID)
        XCTAssertEqual(materialization.revision.title, "Tuna Noodle Hotdish")
        XCTAssertEqual(materialization.revision.recipeYield?.originalText, "Serves 8 generously")
        XCTAssertEqual(materialization.revision.media.map(\.role), [.hero, .thumbnail, .gallery])
        XCTAssertEqual(
            materialization.revision.media.map(\.assetName),
            [
                "TunaNoodleHotdishHero",
                "TunaNoodleHotdishThumbnail",
                "TunaNoodleHotdishGallery0",
            ]
        )
        XCTAssertEqual(materialization.revision.equipment.count, 5)
        XCTAssertEqual(materialization.revision.ingredientSections.map(\.ingredients.count), [6, 10, 3])
        XCTAssertEqual(materialization.revision.instructionSections.map(\.steps.count), [6, 8, 8])
        XCTAssertEqual(
            materialization.revision.ingredientSections.last?.ingredients[1].quantity?.lowerBound,
            RationalQuantity(numerator: 1, denominator: 2)
        )
        XCTAssertTrue(materialization.revision.instructionSections[1].steps[1].text.contains("Montreal"))
        XCTAssertTrue(materialization.revision.instructionSections[1].steps[3].text.contains("cayenne"))
        XCTAssertTrue(materialization.revision.instructionSections[1].steps[5].text.contains("burned electrical wire"))
    }

    func testTunaNoodleHotdishVariantsCarryObservedTimings() throws {
        let reference = try XCTUnwrap(SampleRecipeCatalog.loadManifest().recipes.first)

        for localeIdentifier in try LocalizationPolicyFixture.load().locales {
            let variant = try XCTUnwrap(
                reference.variant(preferredLanguages: [localeIdentifier])
            )
            let revision = try SampleRecipeCatalog.loadRecipe(variant).revision

            XCTAssertEqual(revision.prepDuration?.seconds, 1_800)
            XCTAssertEqual(revision.cookDuration?.seconds, 1_200)
            XCTAssertEqual(revision.totalDuration?.seconds, 3_600)
        }
    }

    func testTunaNoodleHotdishLocalizesContributorProductName() throws {
        let reference = try XCTUnwrap(SampleRecipeCatalog.loadManifest().recipes.first)
        let expectedAuthors = [
            "en-US": "Kitchen Memory contributors",
            "en-GB": "Kitchen Memory contributors",
            "de-DE": "Mitwirkende von Küchengedächtnis",
            "it-IT": "Collaboratori di Memoria di cucina",
            "es-ES": "Colaboradores de Memoria de cocina",
            "es-MX": "Colaboradores de Memoria de cocina",
            "fr-CA": "Contributeurs de Mémoire de cuisine",
            "ja-JP": "キッチンメモリーの貢献者",
            "pt-BR": "Colaboradores do Memória de Cozinha",
            "fr-FR": "Contributeurs de Mémoire de cuisine",
        ]

        for (localeIdentifier, expectedAuthor) in expectedAuthors {
            let variant = try XCTUnwrap(
                reference.variant(preferredLanguages: [localeIdentifier])
            )
            let revision = try SampleRecipeCatalog.loadRecipe(variant).revision

            XCTAssertEqual(revision.authorName, expectedAuthor)
        }
    }

    func testDirtyFriedRicePreservesFuzzyAmountsSourceAndThermalTechnique() throws {
        let manifest = try SampleRecipeCatalog.loadManifest()
        let reference = try XCTUnwrap(
            manifest.recipes.first {
                $0.variants.contains { $0.dataAssetName == "DirtyFriedRiceRecipe-en-US" }
            }
        )
        let document = try SampleRecipeCatalog.loadRecipe(
            try XCTUnwrap(reference.variant(preferredLanguages: ["en-US"]))
        )
        let destinationKitchenID = Kitchen.ID()
        let materialization = try document.materialize(in: destinationKitchenID)
        let revision = materialization.revision

        XCTAssertEqual(materialization.recipe.kitchenID, destinationKitchenID)
        XCTAssertEqual(revision.title, "Dirty Fried Rice")
        XCTAssertEqual(revision.authorName, "cTwelve")
        XCTAssertEqual(revision.recipeYield?.originalText, "Makes one enormous skillet")
        XCTAssertNil(revision.totalDuration)
        XCTAssertEqual(
            revision.source?.canonicalURL?.absoluteString,
            "https://x.com/theCTwelve/status/2089465462723682809"
        )
        XCTAssertEqual(revision.media.map(\.role), [.hero])
        XCTAssertEqual(revision.media.map(\.assetName), ["DirtyFriedRiceHero"])
        XCTAssertEqual(revision.equipment.count, 5)
        XCTAssertEqual(revision.ingredientSections.map(\.ingredients.count), [8, 6])
        XCTAssertEqual(revision.instructionSections.map(\.steps.count), [3, 4, 4])
        XCTAssertEqual(
            revision.ingredientSections[0].ingredients[0].quantity?.lowerBound,
            RationalQuantity(numerator: 13, denominator: 10)
        )
        XCTAssertEqual(
            revision.ingredientSections[1].ingredients[4].quantity?.text,
            "to taste"
        )
        XCTAssertEqual(revision.instructionSections[2].steps[0].name, "KILL THE HEAT")
        XCTAssertTrue(revision.instructionSections[2].steps[1].text.contains("snaps into focus"))
        XCTAssertTrue(revision.instructionSections[2].steps[3].text.contains("thermal flywheel"))
    }

    func testRedEnginePreservesObservedCookAndConditionalSeasoning() throws {
        let manifest = try SampleRecipeCatalog.loadManifest()
        let reference = try XCTUnwrap(
            manifest.recipes.first {
                $0.variants.contains { $0.dataAssetName == "RedEngineRecipe-en-US" }
            }
        )
        let document = try SampleRecipeCatalog.loadRecipe(
            try XCTUnwrap(reference.variant(preferredLanguages: ["en-US"]))
        )
        let revision = document.revision

        XCTAssertEqual(revision.title, "The Red Engine")
        XCTAssertEqual(
            revision.recipeYield?.originalText,
            "Makes one very large batch with substantial leftovers"
        )
        XCTAssertNil(revision.source?.canonicalURL)
        XCTAssertNil(revision.prepDuration)
        XCTAssertNil(revision.cookDuration)
        XCTAssertNil(revision.totalDuration)
        XCTAssertNil(reference.variant(preferredLanguages: ["en-US"])?.heroImageAssetName)
        XCTAssertEqual(revision.media.map(\.role), [.gallery])
        XCTAssertEqual(revision.media.map(\.assetName), ["RedEngineGallery0"])
        XCTAssertEqual(revision.ingredientSections.map(\.ingredients.count), [11, 10])
        XCTAssertEqual(revision.instructionSections.map(\.steps.count), [3, 2, 1])
        XCTAssertTrue(revision.ingredientSections[0].ingredients[2].originalText.contains("comically large"))
        XCTAssertTrue(revision.ingredientSections[0].ingredients[9].originalText.contains("Hunt's"))
        XCTAssertEqual(
            revision.ingredientSections[1].ingredients[5].quantity?.lowerBound,
            RationalQuantity(numerator: 1, denominator: 2)
        )
        XCTAssertTrue(revision.ingredientSections[1].ingredients[7].isOptional)
        XCTAssertEqual(revision.ingredientSections[1].ingredients[7].note?.contains("tomato-bright"), true)
        XCTAssertEqual(revision.instructionSections[1].steps[1].duration?.seconds, 1_800)
        XCTAssertEqual(revision.instructionSections[1].steps[1].name?.contains("Stop screwing"), true)
    }

    func testLocaleSelectionHonorsPreferenceOrderAndFallbacks() throws {
        let reference = try XCTUnwrap(SampleRecipeCatalog.loadManifest().recipes.first)

        XCTAssertEqual(
            reference.variant(preferredLanguages: ["fr-BE", "es-MX"])?.localeIdentifier,
            "fr-CA",
            "A same-language variant should win before a later exact preference."
        )
        XCTAssertEqual(reference.variant(preferredLanguages: ["en-GB"])?.localeIdentifier, "en-GB")
        XCTAssertEqual(reference.variant(preferredLanguages: ["en-AU"])?.localeIdentifier, "en-US")
        XCTAssertEqual(reference.variant(preferredLanguages: ["es-MX"])?.localeIdentifier, "es-MX")
        XCTAssertEqual(reference.variant(preferredLanguages: ["es-ES"])?.localeIdentifier, "es-ES")
        XCTAssertEqual(reference.variant(preferredLanguages: ["fr-FR"])?.localeIdentifier, "fr-FR")
        XCTAssertEqual(reference.variant(preferredLanguages: ["es-AR"])?.localeIdentifier, "es-MX")
        XCTAssertEqual(reference.variant(preferredLanguages: ["ja-JP"])?.localeIdentifier, "ja-JP")
        XCTAssertEqual(reference.variant(preferredLanguages: ["pt-PT"])?.localeIdentifier, "pt-BR")
        XCTAssertEqual(reference.variant(preferredLanguages: ["fy-NL"])?.localeIdentifier, "en-US")
        XCTAssertEqual(reference.variant(preferredLanguages: [])?.localeIdentifier, "en-US")
    }

    func testEditionSelectionDoesNotDependOnManifestOrderOrInventFallbacks() {
        let editions = ["fr-FR", "es-ES", "en-GB", "pt-BR", "ja-JP", "fr-CA", "es-MX", "en-US"].map {
            LocalizedSampleRecipeReference(
                localeIdentifier: $0, recipeID: Recipe.ID(), dataAssetName: $0, heroImageAssetName: nil
            )
        }
        let cases: [([String], String)] = [
            (["fr_FR"], "fr-FR"),
            (["fr-BE", "es-ES"], "fr-CA"),
            (["es-AR", "fr-FR"], "es-MX"),
            (["es-ES"], "es-ES"),
            (["en-AU"], "en-US"),
            (["pt-PT"], "pt-BR"),
            (["ja"], "ja-JP"),
            (["fy-NL", "en-GB"], "en-GB"),
            (["fy-NL"], "en-US"),
            ([], "en-US"),
        ]
        for variants in [editions, Array(editions.reversed())] {
            let family = SampleRecipeReference(familyID: UUID(), variants: variants)
            for (preferences, expected) in cases {
                XCTAssertEqual(
                    family.variant(preferredLanguages: preferences),
                    editions.first { $0.localeIdentifier == expected },
                    "\(preferences)"
                )
            }
        }
        let noDesignatedEditions = SampleRecipeReference(
            familyID: UUID(),
            variants: editions.filter { ["en-GB", "es-ES", "fr-FR"].contains($0.localeIdentifier) }
        )
        XCTAssertNil(noDesignatedEditions.variant(preferredLanguages: ["es-AR"]))
        XCTAssertNil(noDesignatedEditions.variant(preferredLanguages: []))
        XCTAssertEqual(
            noDesignatedEditions.variant(preferredLanguages: ["es-AR", "fr-FR"])?.localeIdentifier,
            "fr-FR"
        )
    }

    func testLocalizedSamplesCarryMatchingAuthoredLanguageAndDistinctIdentity() throws {
        let manifest = try SampleRecipeCatalog.loadManifest()

        for localeIdentifier in try LocalizationPolicyFixture.load().locales {
            let references = try SampleRecipeCatalog.localizedRecipes(
                in: manifest,
                preferredLanguages: [localeIdentifier]
            )
            XCTAssertEqual(references.count, 3)
            XCTAssertEqual(Set(references.map(\.recipeID)).count, 3)

            for reference in references {
                let document = try SampleRecipeCatalog.loadRecipe(reference)
                XCTAssertEqual(document.revision.contentLanguage?.rawValue, localeIdentifier)
                XCTAssertEqual(document.recipeID, reference.recipeID)
            }
        }
    }
}
