// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenMemory
import XCTest

struct LocalizationPolicyFixture: Decodable {
  let sourceLanguage: String
  let locales: [String]
  let productNames: [String: String]
  let integerPlurals: [String: [String: [Int]]]

  static func load() throws -> Self {
    let url = try XCTUnwrap(
      Bundle(for: LocalizationCatalogTests.self).url(forResource: "LocalizationPolicy", withExtension: "json")
    )
    return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
  }
}

@MainActor
final class LocalizationCatalogTests: XCTestCase {
  func testCompiledApplicationUsesNativeLanguageMatchingAndDevelopmentFallback() throws {
    let policy = try LocalizationPolicyFixture.load()
    let application = SampleRecipeCatalog.resourceBundle
    let supported = application.localizations.filter { $0 != "Base" }
    XCTAssertEqual(Set(supported), Set(policy.locales))
    XCTAssertEqual(application.developmentLocalization, policy.sourceLanguage)
    let ordered = [policy.sourceLanguage] + supported.filter { $0 != policy.sourceLanguage }

    XCTAssertEqual(Bundle.preferredLocalizations(from: ordered, forPreferences: ["fy-NL", "es-MX", "de-DE"]).first,
                   "es-MX")
    XCTAssertEqual(Bundle.preferredLocalizations(from: ordered, forPreferences: ["de-DE", "es-MX"]).first,
                   "de-DE")
    let french = Bundle.preferredLocalizations(from: ordered, forPreferences: ["fr-BE", "es-MX"]).first
    XCTAssertTrue(french == "fr-CA" || french == "fr-FR", "Expected a packaged French edition")
    XCTAssertEqual(Bundle.preferredLocalizations(from: ordered, forPreferences: ["fy-NL"]).first,
                   policy.sourceLanguage)

    let selected = try XCTUnwrap(application.preferredLocalizations.first)
    XCTAssertTrue(supported.contains(selected))
    let name = LocalizedStringResource.kitchenDefaultName
    XCTAssertEqual(String(localized: name), name.localized(for: Locale(identifier: selected)))
    XCTAssertEqual(name.localized(for: Locale(identifier: "fy-NL")),
                   name.localized(for: Locale(identifier: policy.sourceLanguage)))
  }

  func testCompiledIntegerPluralsRenderEverySourceCountCase() throws {
    let policy = try LocalizationPolicyFixture.load()
    let catalog = try loadCatalog()
    XCTAssertEqual(catalog["sourceLanguage"] as? String, policy.sourceLanguage)
    let entries = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
    let formatters: [(Int) -> LocalizedStringResource] = [
      { .importReviewConcernReviewNoteCount(count: $0) },
      { .recipeImportConcernUnparsedIngredientCount(count: $0) },
      { .recipeImportConcernProvisionalIngredientCount(count: $0) },
      { .recipeImportConcernIgnoredSourceBlockCount(count: $0) },
      { .recipeImportConcernReferencedImageCount(count: $0) },
      { .recipeImportAnnouncementCandidateCount(count: $0) },
      { .recipeComparisonDurationSeconds(count: $0) },
      { .settingsSamplesRemoveCount(count: $0) },
    ]
    let byKey = Dictionary(uniqueKeysWithValues: formatters.map { ($0(0).key, $0) })
    var tested: Set<String> = []
    for (key, entry) in entries {
      let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: Any]])
      XCTAssertEqual(Set(localizations.keys), Set(policy.locales))
      guard integerPluralBranches(in: localizations[policy.sourceLanguage]) != nil else { continue }
      tested.insert(key)
      let formatter = try XCTUnwrap(byKey[key], "Add compiled count coverage for \(key)")
      for tag in policy.locales {
        let locale = Locale(identifier: tag)
        let categories = try XCTUnwrap(policy.integerPlurals[tag])
        let translations = try XCTUnwrap(integerPluralBranches(in: localizations[tag]))
        XCTAssertEqual(Set(translations.keys), Set(categories.keys), "\(key)/\(tag)")
        for (category, counts) in categories {
          let branch = try XCTUnwrap(translations[category]?["stringUnit"] as? [String: String])
          let source = try XCTUnwrap(branch["value"])
          for count in counts {
            let expected = source.replacingOccurrences(
              of: #"%1\$\([A-Za-z_]\w*\)(?:lld|d)"#,
              with: count.formatted(.number.locale(locale)),
              options: .regularExpression
            )
            XCTAssertEqual(formatter(count).localized(for: locale), expected, "\(key)/\(tag)/\(category)/\(count)")
          }
        }
      }
    }
    XCTAssertEqual(tested, Set(byKey.keys))
  }

  private func integerPluralBranches(in value: [String: Any]?) -> [String: [String: Any]]? {
    let variations = value?["variations"] as? [String: Any]
    return variations?["plural"] as? [String: [String: Any]]
  }

  func testStableInterfaceLocalizesEveryProductNameMention() throws {
    let policy = try LocalizationPolicyFixture.load()
    let sourceName = try XCTUnwrap(policy.productNames[policy.sourceLanguage])
    let catalog = try loadCatalog()
    let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])

    for (key, rawEntry) in strings {
      let entry = try XCTUnwrap(rawEntry as? [String: Any])
      let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any])
      let english = try XCTUnwrap(localizations[policy.sourceLanguage])
      let englishMentionsProduct = stringUnits(in: english).contains { unit in
        (unit["value"] as? String)?.contains(sourceName) == true
      }
      guard englishMentionsProduct else { continue }

      for locale in policy.locales {
        let localization = try XCTUnwrap(localizations[locale])
        let expectedName = try XCTUnwrap(policy.productNames[locale])
        XCTAssertTrue(
          stringUnits(in: localization).contains { unit in
            (unit["value"] as? String)?.contains(expectedName) == true
          },
          "Product name is not localized for \(key) in \(locale)"
        )
      }
    }
  }

  #if os(macOS)
  func testPackagedCreditsHaveOneOrdinaryResourcePerLocale() throws {
    let policy = try LocalizationPolicyFixture.load()
    let bundle = SampleRecipeCatalog.resourceBundle
    for locale in policy.locales {
      let url = try XCTUnwrap(bundle.url(forResource: "Credits", withExtension: "rtf",
                                        subdirectory: nil, localization: locale))
      XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "\(locale).lproj")
      let content = try String(contentsOf: url, encoding: .utf8)
      XCTAssertTrue(content.hasPrefix(#"{\rtf"#), locale)
    }
  }
  #endif

  func testSystemProductNameCatalogMatchesFilesystemAndLocalizedNames() throws {
    let policy = try LocalizationPolicyFixture.load()
    let catalog = try loadCatalog(named: "InfoPlistLocalizationCatalog")
    XCTAssertEqual(catalog["sourceLanguage"] as? String, policy.sourceLanguage)
    let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
    XCTAssertEqual(
      Set(strings.keys),
      Set(["CFBundleDisplayName", "CFBundleName", "NSHumanReadableCopyright", "NSCameraUsageDescription"])
    )

    for key in ["CFBundleDisplayName", "CFBundleName"] {
      let entry = try XCTUnwrap(strings[key] as? [String: Any])
      let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any])
      XCTAssertEqual(Set(localizations.keys), Set(policy.locales))

      for locale in policy.locales {
        let localization = try XCTUnwrap(localizations[locale])
        let unit = try XCTUnwrap(stringUnits(in: localization).first)
        XCTAssertEqual(unit["state"] as? String, "translated")
        XCTAssertEqual(unit["value"] as? String, policy.productNames[locale])
      }
    }

    let camera = try XCTUnwrap(strings["NSCameraUsageDescription"] as? [String: Any])
    let purposes = try XCTUnwrap(camera["localizations"] as? [String: Any])
    XCTAssertEqual(Set(purposes.keys), Set(policy.locales))
    for locale in policy.locales {
      let unit = try XCTUnwrap(stringUnits(in: try XCTUnwrap(purposes[locale])).first)
      XCTAssertEqual(unit["state"] as? String, "translated")
      XCTAssertFalse(try XCTUnwrap(unit["value"] as? String).isEmpty)
    }

    let copyright = try XCTUnwrap(strings["NSHumanReadableCopyright"] as? [String: Any])
    let copyrightLocalizations = try XCTUnwrap(
      copyright["localizations"] as? [String: Any]
    )
    for locale in policy.locales {
      let localization = try XCTUnwrap(copyrightLocalizations[locale])
      let unit = try XCTUnwrap(stringUnits(in: localization).first)
      let expectedName = try XCTUnwrap(policy.productNames[locale])
      XCTAssertEqual((unit["value"] as? String)?.contains(expectedName), true)
    }
  }

  #if os(iOS)
  func testHostedApplicationBundleContainsLocalizedLaunchScreenStrings() throws {
    let policy = try LocalizationPolicyFixture.load()
    let storyboardKeys = ["KmT-it-Le1.text", "PrP-ar-InG.text", "CpR-ig-Ht1.text"]
    let applicationBundleURL = Bundle.main.bundleURL

    for locale in policy.locales {
      let stringsURL = applicationBundleURL
        .appendingPathComponent("\(locale).lproj", isDirectory: true)
        .appendingPathComponent("LaunchScreen.strings")
      XCTAssertTrue(
        FileManager.default.fileExists(atPath: stringsURL.path),
        "Missing bundled LaunchScreen.strings for \(locale)"
      )

      let data = try Data(contentsOf: stringsURL)
      let propertyList = try PropertyListSerialization.propertyList(
        from: data,
        options: [],
        format: nil
      )
      let localizedStrings = try XCTUnwrap(
        propertyList as? [String: String],
        "Malformed LaunchScreen.strings for \(locale)"
      )

      for key in storyboardKeys {
        let value = try XCTUnwrap(
          localizedStrings[key],
          "Missing storyboard key \(key) for \(locale)"
        )
        XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }

      let productTitle = try XCTUnwrap(localizedStrings[storyboardKeys[0]])
      XCTAssertEqual(productTitle, policy.productNames[locale])
    }
  }
  #endif

  private func loadCatalog(named resource: String = "LocalizationCatalog") throws -> [String: Any] {
    let catalogURL = try XCTUnwrap(
      Bundle(for: Self.self).url(
        forResource: resource,
        withExtension: "json"
      ),
      "The raw String Catalog contract was not embedded in the test bundle."
    )
    let data = try Data(contentsOf: catalogURL)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  private func stringUnits(in value: Any) -> [[String: Any]] {
    if let dictionary = value as? [String: Any] {
      var units: [[String: Any]] = []
      if let unit = dictionary["stringUnit"] as? [String: Any] {
        units.append(unit)
      }
      for child in dictionary.values {
        units.append(contentsOf: stringUnits(in: child))
      }
      return units
    }
    if let array = value as? [Any] {
      return array.flatMap(stringUnits)
    }
    return []
  }
}
