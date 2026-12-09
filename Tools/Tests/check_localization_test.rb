#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "minitest/autorun"
require_relative "../check-localization"

class LocalizationContractTest < Minitest::Test
  Contract = KitchenMemory::LocalizationContract

  def fixture
    {"sourceLanguage" => "en-US", "strings" => {"screen.title" => {
      "extractionState" => "manual", "comment" => "Screen heading",
      "localizations" => %w[en-US es-MX fr-CA].to_h { |locale|
        [locale, {"stringUnit" => {"state" => "translated", "value" => "%1$(count)lld items"}}]
      }
    }}}
  end

  def policy
    {"sourceLanguage" => "en-US", "locales" => %w[en-US es-MX fr-CA]}
  end

  def plural_policy
    locales = %w[en-US es-MX ja-JP]
    policy.merge("locales" => locales, "productNames" => locales.to_h { |locale| [locale, "Product"] },
      "pluralReference" => "CLDR 48", "integerPlurals" => {
      "en-US" => {"one" => [1], "other" => [0, 2, 1_000_000]},
      "es-MX" => {"one" => [1], "many" => [1_000_000], "other" => [0, 2]},
      "ja-JP" => {"other" => [0, 1, 2, 1_000_000]}
    })
  end

  def test_intent_metadata_only_accepts_catalogued_semantic_keys_in_its_adapter
    file = "KitchenMemory/Modules/Integrations/RecipeAppIntents.swift"
    source = 'static let title = LocalizedStringResource("integration.find.title")'
    entries = {"integration.find.title" => {}}
    assert_empty Contract.source_errors({file => source}, entries, {})
    refute_empty Contract.source_errors({"View.swift" => source}, entries, {})
    refute_empty Contract.source_errors({file => source}, {}, {})
    refute_empty Contract.source_errors({file => "// " + source}, entries, {})
    refute_empty Contract.source_errors({file => source.sub("integration.find.title", "screen.title")},
                                        {"screen.title" => {}}, {})
    refute_empty Contract.source_errors({file => source.sub("static let title", "let arbitrary")}, entries, {})
  end

  def test_policy_requires_reviewed_count_examples_for_each_enabled_locale
    assert_empty Contract.policy_errors(plural_policy)
    rules = plural_policy
    rules["integerPlurals"]["ja-JP"]["other"].delete(1_000_000)
    refute_empty Contract.policy_errors(rules)
    rules = plural_policy
    rules["integerPlurals"]["es-MX"]["other"] << 1
    refute_empty Contract.policy_errors(rules)
    rules = plural_policy
    rules["locales"] << "pt-BR"
    refute_empty Contract.policy_errors(rules)
  end

  def test_catalog_rejects_plural_branches_with_no_integer_operand
    catalog = plural_fixture
    catalog["strings"]["screen.title"]["localizations"].each_value do |localization|
      localization["variations"]["plural"].each_value do |category|
        category["stringUnit"]["value"] = "%1$(count)@"
      end
    end
    refute_empty Contract.catalog_errors(catalog, plural_policy)
  end

  def test_metadata_requires_known_keys_and_exact_localized_product_names
    contract = plural_policy
    metadata = {"sourceLanguage" => "en-US", "strings" =>
      %w[CFBundleDisplayName CFBundleName NSHumanReadableCopyright NSCameraUsageDescription].to_h do |key|
        [key, {"extractionState" => "manual", "comment" => "System metadata",
          "localizations" => contract.fetch("productNames").transform_values do |name|
            {"stringUnit" => {"state" => "translated", "value" => name}}
          end}]
      end}
    assert_empty Contract.catalog_errors(metadata, contract, metadata: true)
    metadata["strings"]["CFBundleName"]["localizations"]["ja-JP"]["stringUnit"]["value"] = "Wrong"
    refute_empty Contract.catalog_errors(metadata, contract, metadata: true)
    metadata["strings"].delete("CFBundleDisplayName")
    assert_includes Contract.catalog_errors(metadata, contract, metadata: true), "metadata keys mismatch"
  end

  def plural_fixture
    values = {
      "en-US" => {"one" => "%1$(count)lld note", "other" => "%1$(count)lld notes"},
      "es-MX" => {"one" => "%1$(count)lld nota", "many" => "%1$(count)lld de notas",
                  "other" => "%1$(count)lld notas"},
      "ja-JP" => {"other" => "メモ%1$(count)lld件"}
    }
    catalog = fixture
    catalog["strings"]["screen.title"]["localizations"] = values.transform_values do |categories|
      {"variations" => {"plural" => categories.transform_values do |value|
        {"stringUnit" => {"state" => "translated", "value" => value}}
      end}}
    end
    catalog
  end

  def test_locale_categories_follow_integer_policy_instead_of_english_shape
    assert_empty Contract.catalog_errors(plural_fixture, plural_policy)

    [
      ["ja-JP", ->(x) { x["one"] = x["other"] }],
      ["ja-JP", ->(x) { x.delete("other") }],
      ["es-MX", ->(x) { x.delete("many") }],
      ["es-MX", ->(x) { x["many"]["stringUnit"]["value"] = "%1$(count)d de notas" }],
      ["es-MX", ->(x) { x["many"]["stringUnit"]["value"] = "%1$(count)lld de %1$(count)lld notas" }],
      ["es-MX", ->(x) { x["many"]["stringUnit"]["value"] = "%%1$(count)lld de notas" }],
      ["es-MX", ->(x) { x["many"]["stringUnit"]["value"] = "%2$(count)lld de notas" }],
      ["es-MX", ->(x) { x["many"]["stringUnit"]["value"] = "%1$(total)lld de notas" }],
      ["en-US", ->(x) { x["one"]["stringUnit"]["value"] = "A note" }]
    ].each do |locale, mutate|
      catalog = plural_fixture
      mutate.call(catalog["strings"]["screen.title"]["localizations"][locale]["variations"]["plural"])
      refute_empty Contract.catalog_errors(catalog, plural_policy), locale
    end
  end

  def test_nested_named_substitutions_validate_plural_leaves_and_structural_metadata
    catalog = plural_fixture
    localizations = catalog["strings"]["screen.title"]["localizations"]
    localizations.transform_values! do |plural|
      unit = {"stringUnit" => {"state" => "translated", "value" => '%#@count@'}}
      iphone = {"stringUnit" => {"state" => "translated", "value" => '%#@count@!'}}
      {"variations" => {"device" => {"other" => unit, "iphone" => iphone}},
       "substitutions" => {"count" => plural.merge("argNum" => 1, "formatSpecifier" => "lld")}}
    end
    assert_empty Contract.catalog_errors(catalog, plural_policy)

    localizations["ja-JP"]["substitutions"]["count"]["formatSpecifier"] = "d"
    refute_empty Contract.catalog_errors(catalog, plural_policy)
    localizations["ja-JP"]["substitutions"]["count"]["formatSpecifier"] = "lld"
    localizations["ja-JP"]["variations"]["device"].delete("iphone")
    refute_empty Contract.catalog_errors(catalog, plural_policy)
  end

  def test_complete_catalog_and_generated_usage_pass
    assert_empty Contract.catalog_errors(fixture, policy)
    assert_empty Contract.source_errors({"View.swift" => "Text(.screenTitle)"}, fixture["strings"], {})
  end

  def test_incomplete_stale_unextractable_and_colliding_catalog_entries_fail
    mutations = [
      ->(x) { x["sourceLanguage"] = "en" },
      ->(x) { x["strings"]["screen.title"]["localizations"].delete("fr-CA") },
      ->(x) { x["strings"]["screen.title"]["extractionState"] = "stale" },
      ->(x) { x["strings"]["screen.title"]["shouldTranslate"] = false },
      ->(x) { x["strings"]["screen.title"]["comment"] = " " },
      ->(x) { x["strings"]["English sentence"] = x["strings"].delete("screen.title") },
      ->(x) { x["strings"]["screen-title"] = x["strings"]["screen.title"] },
      ->(x) { x["strings"]["screen.title"]["localizations"]["fr-CA"]["stringUnit"]["state"] = "needs_review" },
      ->(x) { x["strings"]["screen.title"]["localizations"]["fr-CA"]["stringUnit"]["value"] = "%1$(other)lld items" }
    ]
    mutations.each do |mutation|
      catalog = fixture
      mutation.call(catalog)
      refute_empty Contract.catalog_errors(catalog, policy)
    end
  end

  def test_unsupported_and_unnamed_printf_conversions_are_rejected
    ["%1$(amount)f", "%1$(other).2f", "%f", "%1$llu"].each do |value|
      catalog = fixture
      catalog["strings"]["screen.title"]["localizations"].each_value do |localized|
        localized["stringUnit"]["value"] = value
      end
      refute_empty Contract.catalog_errors(catalog, policy), value
    end
  end

  def test_history_requires_a_reason_and_comments_do_not_count_as_live_usage
    entries = fixture["strings"]
    source = {"View.swift" => "// Text(.screenTitle)\n/* .screenTitle */"}
    refute_empty Contract.source_errors(source, entries, {})
    refute_empty Contract.source_errors({"View.swift" => 'let example = ".screenTitle"'}, entries, {})
    assert_empty Contract.source_errors(source, entries, {"screen.title" => "Retained previous release heading"})
    refute_empty Contract.source_errors(source, entries, {"screen.title" => " "})
  end

  def test_ui_literals_indirection_and_raw_keys_are_detected
    ['Text("English")', 'Text(#"English"#)', "Text(\"\"\"\nEnglish\n\"\"\")",
     'let heading = "English"; Text(heading)', 'String(localized: "screen.title")',
     'Label("English", systemImage: "book")', 'view.accessibilityValue("English")'].each do |source|
      refute_empty Contract.source_errors({"View.swift" => source}, {}, {}), source
    end
    assert_empty Contract.source_errors({"View.swift" => 'let title = "internal"; func row(title: String) { Text(title) }'}, {}, {})
    refute_empty Contract.source_errors({"View.swift" => "let title = \"English\"\nText(title)"}, {}, {})
    assert_empty Contract.source_errors({"View.swift" => 'Text(recipe.title) // Text("Old example")'}, {}, {})
    assert_empty Contract.source_errors({"View.swift" => 'let url = "https://example.com"; Text(.screenTitle)'}, fixture["strings"], {})
  end

  def test_nonprose_exception_is_exact_and_scoped
    exception = [{"path" => "Quantity.swift", "literal" => "/", "reason" => "Fraction separator"}]
    assert_empty Contract.source_errors({"Quantity.swift" => 'Text(verbatim: "/")'}, {}, {}, exception)
    refute_empty Contract.source_errors({"Other.swift" => 'Text(verbatim: "/")'}, {}, {}, exception)
    refute_empty Contract.source_errors({"Quantity.swift" => 'Text(verbatim: "English")'}, {}, {}, exception)
  end

  def test_framework_rejects_localization_dependencies_and_default_interface_names
    ['import SwiftUI', 'String(localized: .kitchenName)',
     'NSLocalizedString("name", comment: "")', 'LocalizedStringResource.kitchenName',
     'bundle.localizedString(forKey: key, value: nil, table: nil)',
     'func prepare(named name: String = "Home Kitchen") {}',
     'init(sampleFolderName: String = "Sample Pack") {}',
     'Text("Hello")'].each do |source|
      refute_empty Contract.framework_errors({"KitchenKit/Logic.swift" => source}, []), source
    end
    %w[KitchenKit/Localizable.xcstrings KitchenKit/fr.lproj/Localizable.strings
       KitchenKit/Localizable.stringsdict].each do |resource|
      refute_empty Contract.framework_errors({}, [resource]), resource
    end
    assert_empty Contract.framework_errors({"KitchenKit/Parser.swift" => <<~SWIFT}, [])
      let vocabulary = ["cups", "tablespoons"]
      let key = "recipe.title"
      let diagnostic = "Missing recipe"
      let example = "String(localized: key)"
      // import SwiftUI
      func prepare(named name: String) {}
    SWIFT
  end

  def test_application_default_name_boundaries_reject_literal_fallbacks
    {
      "KitchenMemory/Modules/Composition/AppRuntime.swift" => 'prepareInitialKitchenWithStatus(named: "Home Kitchen")',
      "KitchenMemory/Modules/PlatformAdapters/AppStoreRefresh.swift" => 'let name = kitchen?.name ?? "Home Kitchen"',
    }.each do |path, source|
      refute_empty Contract.default_name_errors({path => source})
    end
    assert_empty Contract.default_name_errors({
      "KitchenMemory/Modules/PlatformAdapters/AppStoreRefresh.swift" =>
        'let name = kitchen?.name ?? LocalizedStringResource.kitchenDefaultName.localized(for: locale)',
    })
  end
  def test_launch_screen_requires_complete_nonempty_translations_for_every_locale
    storyboard = '<document><label id="title" text="Title"/></document>'
    translations = {"en-US" => '"title.text" = "Title";', "fr-CA" => '"title.text" = "Titre";'}
    locales = translations.keys
    assert_empty Contract.launch_screen_errors(storyboard, translations, locales)
    [nil, '', '"other.text" = "Titre";', '"title.text" = " ";',
     '"title.text" = "Titre"; "title.text" = "Autre";', '"title.text" = "Titre"'].each do |invalid|
      refute_empty Contract.launch_screen_errors(storyboard, translations.merge("fr-CA" => invalid), locales)
    end
  end

end
