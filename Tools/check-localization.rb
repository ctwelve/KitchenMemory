#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "json"
require_relative "kitchenkit-package"
require "rexml/document"

module KitchenMemory
  # Source/resource checks complement Xcode's generated-symbol type checking and
  # hosted resource tests. This is a bounded source guard, not a Swift type checker.
  module LocalizationContract
    SEMANTIC_KEY = /\A[a-z][a-z0-9]*(?:\.[a-z0-9][a-z0-9-]*)+\z/
    PLACEHOLDER = /%([1-9]\d*)\$\(([A-Za-z_]\w*)\)(lld|d|@)/
    SUBSTITUTION = /%(?:([1-9]\d*)\$)?\#@([A-Za-z_]\w*)@/
    # Other printf conversions must be deliberately added with compiled formatter
    # coverage; silently ignoring an unfamiliar conversion loses operand safety.
    OTHER_PLACEHOLDER = /%(?:\d+\$)?(?:\([^)]+\))?[-+#0']*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|L|q|z|t|j)?[A-Za-z@]/
    FORMAT_TOKEN = Regexp.union(/%%/, PLACEHOLDER, SUBSTITUTION, OTHER_PLACEHOLDER)
    PLURAL_CATEGORIES = %w[zero one two few many other].freeze
    METADATA_KEYS = %w[CFBundleDisplayName CFBundleName NSHumanReadableCopyright NSCameraUsageDescription].freeze
    UI_CALL = /\b(?:Text|Label|Button|Toggle|Section|LabeledContent|ContentUnavailableView|TextField|SecureField|Picker|Menu|GroupBox|DisclosureGroup|ProgressView|Link|DatePicker|Stepper|Slider|NavigationLink|navigationSubtitle|help|navigationTitle|accessibilityLabel|accessibilityValue|accessibilityHint|alert|confirmationDialog)\s*\(\s*(?:verbatim:\s*)?/
    # Swift comments and complete ordinary/raw/multiline string tokens. Keeping
    # strings intact avoids treating URL slashes or comment-like copy as comments.
    TOKEN = /\/\/[^\n]*|\/\*.*?\*\/|\#{0,}(?:""".*?"""|"(?:\\.|[^"\\])*")\#{0,}/m

    module_function

    def symbol(key)
      head, *tail = key.split(/[.-]/)
      head + tail.map { |part| part[0].upcase + part[1..] }.join
    end

    def source_without_comments(source)
      source.gsub(TOKEN) { |token| token.start_with?("//", "/*") ? token.gsub(/[^\n]/, " ") : token }
    end

    def policy_errors(contract)
      errors = []
      locales = contract.fetch("locales")
      rules = contract.fetch("integerPlurals")
      names = contract.fetch("productNames")
      unless locales.is_a?(Array) && !locales.empty? && locales.uniq == locales &&
          locales.all? { |locale| locale.is_a?(String) } && locales.include?(contract["sourceLanguage"])
        return ["invalid source/supported locale inventory"]
      end
      unless names.is_a?(Hash) && names.keys.sort == locales.sort &&
          names.values.all? { |name| name.is_a?(String) && !name.strip.empty? }
        errors << "product names must match the supported locale inventory"
      end
      return errors + ["missing integer plural policy"] unless rules.is_a?(Hash)
      reference = contract["pluralReference"]
      errors << "missing plural rule reference" unless reference.is_a?(String) && !reference.strip.empty?
      (locales - rules.keys).each { |locale| errors << "missing integer plural policy: #{locale}" }
      rules.each do |locale, examples|
        valid = examples.is_a?(Hash) && examples.key?("other") &&
          (examples.keys - PLURAL_CATEGORIES).empty? &&
          examples.values.all? { |counts| counts.is_a?(Array) && !counts.empty? &&
            counts.all? { |count| count.is_a?(Integer) && count >= 0 } }
        counts = valid ? examples.values.flatten : []
        unless valid && counts.uniq == counts && ([0, 1, 2, 1_000_000] - counts).empty?
          errors << "invalid integer plural examples: #{locale}"
        end
      end
      errors
    end

    def format_signature(value, substitutions, location, errors)
      return [] unless value.is_a?(String)
      tokens = []
      value.scan(FORMAT_TOKEN) { tokens << Regexp.last_match[0] }
      signature = tokens.map do |token|
        next if token == "%%"
        if (operand = PLACEHOLDER.match(token))
          ["argument", *operand.captures]
        elsif (reference = SUBSTITUTION.match(token))
          position, name = reference.captures
          metadata = substitutions[name]
          unless metadata.is_a?(Hash) && (position.nil? || position == metadata["argNum"].to_s)
            errors << "undeclared substitution: #{location}/#{name}"
          end
          ["substitution", position.to_s, name]
        else
          errors << "unsupported or unnamed placeholder: #{location}"
          nil
        end
      end.compact
      arguments = signature.select { |operand| operand.first == "argument" }
      [1, 2].each do |index|
        if arguments.group_by { |operand| operand[index] }.values.any? { |items| items.uniq.length > 1 }
          errors << "ambiguous named operand: #{location}"
        end
      end
      signature.sort
    end

    def compare_units(source, translation, substitutions, location, errors)
      value = translation["value"] if translation.is_a?(Hash)
      unless value.is_a?(String) && !value.strip.empty? && translation["state"] == "translated"
        errors << "incomplete value: #{location}"
        return []
      end
      expected = format_signature(source.is_a?(Hash) ? source["value"] : nil, substitutions, location, errors)
      actual = format_signature(value, substitutions, location, errors)
      errors << "placeholder mismatch: #{location}" unless actual == expected
      actual
    end

    # Category names are locale-specific. All branches at the same plural axis
    # preserve the source 'other' structure, argument signature and multiplicity.
    # Nonplural axes, named substitutions and their metadata do not vary by locale.
    def compare_variations(source, translation, location, errors, rules, substitutions, requires_integer)
      unless translation.is_a?(Hash) && source.is_a?(Hash) && !source.empty? &&
          source.keys.sort == translation.keys.sort && (translation.keys - %w[device plural]).empty?
        errors << "variant mismatch: #{location}"
        return
      end
      translation.each do |axis, branches|
        source_branches = source[axis]
        unless branches.is_a?(Hash) && source_branches.is_a?(Hash) && !branches.empty?
          errors << "invalid #{axis} variation: #{location}"
          next
        end
        expected = axis == "plural" ? rules : source_branches.keys
        if expected.nil? || expected.sort != branches.keys.sort
          errors << "#{axis} categories mismatch: #{location} (expected #{Array(expected).sort.join(', ')})"
        end
        branches.each do |category, branch|
          source_branch = source_branches[axis == "plural" ? "other" : category]
          compare_translation(source_branch, branch, "#{location}/#{axis}/#{category}", errors, rules,
                              substitutions, requires_integer: requires_integer || axis == "plural")
        end
      end
    end

    def compare_substitutions(source, translation, location, errors, rules)
      unless source.is_a?(Hash) && translation.is_a?(Hash) && !source.empty? &&
          source.keys.sort == translation.keys.sort
        errors << "substitutions mismatch: #{location}"
        return
      end
      translation.each do |name, node|
        reference = source[name]
        unless name.match?(/\A[A-Za-z_]\w*\z/) && node.is_a?(Hash) && reference.is_a?(Hash) &&
            node["argNum"].is_a?(Integer) && node["argNum"].positive? &&
            %w[d lld].include?(node["formatSpecifier"]) &&
            node.values_at("argNum", "formatSpecifier") == reference.values_at("argNum", "formatSpecifier")
          errors << "substitution operand mismatch: #{location}/#{name}"
          next
        end
        keys = %w[argNum formatSpecifier]
        compare_translation(reference.reject { |key, _| keys.include?(key) },
                            node.reject { |key, _| keys.include?(key) },
                            "#{location}/substitutions/#{name}", errors, rules)
      end
    end

    def compare_translation(source, translation, location, errors, rules, inherited_substitutions = {},
                            requires_integer: false)
      unless source.is_a?(Hash) && translation.is_a?(Hash) && !source.empty? &&
          source.keys.sort == translation.keys.sort &&
          (translation.keys - %w[stringUnit variations substitutions]).empty? &&
          (translation.key?("stringUnit") || translation.key?("variations"))
        errors << "missing or mismatched translation structure: #{location}"
        return
      end
      substitutions = translation["substitutions"].is_a?(Hash) ?
        inherited_substitutions.merge(translation["substitutions"]) : inherited_substitutions
      if translation.key?("stringUnit")
        signature = compare_units(source["stringUnit"], translation["stringUnit"], substitutions, location, errors)
        if requires_integer && !signature.any? { |kind, _, _, type| kind == "argument" && %w[d lld].include?(type) }
          errors << "plural branch must render a named integer operand: #{location}"
        end
      end
      if translation.key?("variations")
        compare_variations(source["variations"], translation["variations"], location, errors, rules,
                           substitutions, requires_integer)
      end
      if translation.key?("substitutions")
        compare_substitutions(source["substitutions"], translation["substitutions"], location, errors, rules)
      end
    end

    def catalog_errors(catalog, contract, metadata: false)
      errors = []
      errors << "source language differs from contract" unless catalog["sourceLanguage"] == contract["sourceLanguage"]
      entries = catalog["strings"]
      return errors + ["missing catalog strings"] unless entries.is_a?(Hash) && !entries.empty?
      errors << "metadata keys mismatch" if metadata && entries.keys.sort != METADATA_KEYS.sort
      generated = {}
      entries.each do |key, entry|
        unless entry.is_a?(Hash)
          errors << "malformed catalog entry: #{key}"
          next
        end
        unless metadata
          errors << "unextractable semantic key: #{key}" unless SEMANTIC_KEY.match?(key)
          name = symbol(key)
          errors << "generated symbol collision: #{key}" if generated.key?(name)
          generated[name] = key
        end
        errors << "unmanaged or stale key: #{key}" unless entry["extractionState"] == "manual"
        errors << "key marked nontranslatable: #{key}" if entry["shouldTranslate"] == false
        comment = entry["comment"]
        errors << "missing translator context: #{key}" unless comment.is_a?(String) && !comment.strip.empty?
        localized = entry["localizations"]
        unless localized.is_a?(Hash)
          errors << "missing localizations: #{key}"
          next
        end
        errors << "locale mismatch: #{key}" unless localized.keys.sort == contract.fetch("locales").sort
        source = localized[contract["sourceLanguage"]]
        localized.each do |locale, value|
          rules = contract.dig("integerPlurals", locale)&.keys
          compare_translation(source, value, "#{key}/#{locale}", errors, rules)
          next unless metadata
          next if key == "NSCameraUsageDescription"
          expected_name = contract.dig("productNames", locale)
          text = value.is_a?(Hash) && value["stringUnit"].is_a?(Hash) ? value["stringUnit"]["value"] : nil
          matches = if key == "NSHumanReadableCopyright"
                      expected_name && text.is_a?(String) && text.include?(expected_name)
                    else
                      text == expected_name && !text.nil?
                    end
          errors << "metadata product name mismatch: #{key}/#{locale}" unless matches
        end
      end
      errors
    end

    # Xcode extracts App Intents metadata before runtime. Only declaration
    # positions in this adapter require a direct, catalogued literal initializer.
    def intent_metadata(path, source, entries)
      return {} unless path.end_with?("KitchenMemory/Modules/Integrations/RecipeAppIntents.swift")
      positions = {}
      source.to_enum(:scan, /\bLocalizedStringResource\("((?:integration\.)[a-z0-9.-]+)"\)/).each do
        match = Regexp.last_match
        key = match[1]
        next unless entries.key?(key)
        prefix = source[0...match.begin(0)]
        next unless prefix.match?(/(?:static let title(?:\s*:\s*LocalizedStringResource)?\s*=|IntentDescription\(|@Parameter\(title:|TypeDisplayRepresentation\(\s*name:)\s*\z/)
        positions[match.begin(0)] = key
      end
      positions
    end

    def source_errors(sources, entries, retained, exceptions = [])
      errors = []
      clean = sources.transform_values { |source| source_without_comments(source) }
      intent_keys = clean.to_h { |path, source| [path, intent_metadata(path, source, entries)] }
      metadata = intent_keys.values.flat_map(&:values)
      all_source = clean.values.map { |source| source.gsub(TOKEN) { |token| " " * token.length } }.join("\n")
      entries.each_key do |key|
        used = metadata.include?(key) || all_source.match?(/\.#{Regexp.escape(symbol(key))}\b/)
        errors << "orphan key needs removal or documented retention: #{key}" unless used || retained.key?(key)
        errors << "retention is no longer needed: #{key}" if used && retained.key?(key)
      end
      retained.each do |key, reason|
        errors << "invalid retained key: #{key}" unless entries.key?(key) && reason.is_a?(String) && !reason.strip.empty?
      end
      clean.each do |path, source|
        string_ranges = []
        source.to_enum(:scan, TOKEN).each do
          string_ranges << (Regexp.last_match.begin(0)...Regexp.last_match.end(0))
        end
        source.to_enum(:scan, UI_CALL).each do
          match = Regexp.last_match
          next if string_ranges.any? { |range| range.cover?(match.begin(0)) }
          argument = source[match.end(0)..]
          literal = argument.match?(/\A\#*"/)
          identifier = argument[/\A([A-Za-z_]\w*)\s*[,)]/, 1]
          # Only an immediately preceding binding is unambiguous without Swift
          # scope/type analysis. Never treat a file-wide name as literal provenance.
          prefix = source[0...match.begin(0)]
          binding = identifier && prefix.match?(/\b(?:let|var)\s+#{Regexp.escape(identifier)}(?:\s*:\s*(?:String|LocalizedStringResource|LocalizedStringKey))?\s*=\s*(?:#{TOKEN.source})\s*;?\s*\z/m)
          next unless literal || binding
          exception = exceptions.find do |item|
            path.end_with?(item.fetch("path")) && argument.start_with?(item.fetch("literal").dump) &&
              !item.fetch("reason", "").strip.empty?
          end
          next if exception
          line = source[0...match.begin(0)].count("\n") + 1
          errors << "#{path}:#{line}: literal interface text; use a generated localization symbol"
        end
        source.to_enum(:scan, /\b(?:String\s*\(\s*localized:|LocalizedStringResource\s*\(|NSLocalizedString\s*\()\s*\#*"/).each do
          start = Regexp.last_match.begin(0)
          next if string_ranges.any? { |range| range.cover?(start) } || intent_keys.fetch(path).key?(start)
          line = source[0...start].count("\n") + 1
          errors << "#{path}:#{line}: raw localization key bypasses generated symbols"
        end
      end
      errors
    end

    # Deliberately permits parser vocabulary, persisted keys, authored content,
    # and diagnostics. Only interface dependencies and named defaults are guarded.
    def framework_errors(sources, resources)
      errors = source_errors(sources, {}, {})
      sources.each do |path, source|
        clean = source_without_comments(source)
        code = clean.gsub(TOKEN) { |token| " " * token.length }
        if code.match?(/\b(?:import\s+SwiftUI|LocalizedStringResource|LocalizedStringKey|NSLocalizedString|String\s*\(\s*localized:|localizedString\s*\(\s*forKey:)/)
          errors << "#{path}: framework must not depend on interface localization"
        end
        if code.match?(/\b(?:named\s+name|sampleFolderName|sampleTagName)\s*:\s*String\s*=/)
          errors << "#{path}: interface default names must be supplied by the application"
        end
      end
      resources.each do |path|
        if path.match?(/\.(?:xcstrings|strings|stringsdict)\z|\.lproj(?:\/|\z)/)
          errors << "#{path}: framework must not contain localization resources"
        end
      end
      errors
    end

    def default_name_errors(sources)
      sources.map do |path, source|
        next unless path.end_with?("Composition/AppRuntime.swift", "PlatformAdapters/AppStoreRefresh.swift")
        clean = source_without_comments(source)
        if clean.match?(/(?:\b(?:named|sampleFolderName|sampleTagName)\s*:|\.name\s*\?\?)\s*\#*"/)
          "#{path}: default names must use application localization, not literal fallbacks"
        end
      end.compact
    end

    # Launch storyboards do not participate in generated catalog symbols.
    # Guard their label inventory separately so every supported locale ships it.
    def launch_screen_errors(storyboard, translations, locales)
      document = REXML::Document.new(storyboard)
      keys = REXML::XPath.match(document, "//label[@text]").map { |label| "#{label.attributes.fetch('id')}.text" }.sort
      errors = []
      errors << "LaunchScreen: no translatable labels" if keys.empty?
      locales.each do |locale|
        source = translations[locale]
        unless source
          errors << "LaunchScreen: missing locale #{locale}"
          next
        end
        values = {}
        remaining = source_without_comments(source).gsub(/("(?:\\.|[^"\\])*")\s*=\s*("(?:\\.|[^"\\])*")\s*;/) do
          key, value = JSON.parse(Regexp.last_match(1)), JSON.parse(Regexp.last_match(2))
          errors << "LaunchScreen: duplicate key #{locale}/#{key}" if values.key?(key)
          values[key] = value
          ""
        end
        errors << "LaunchScreen: malformed strings #{locale}" unless remaining.strip.empty?
        errors << "LaunchScreen: label mismatch #{locale}" unless values.keys.sort == keys
        errors << "LaunchScreen: empty translation #{locale}" if values.values.any? { |value| value.strip.empty? }
      end
      errors
    rescue REXML::ParseException, JSON::ParserError => error
      ["LaunchScreen: invalid resource: #{error.message}"]
    end

    def validate(root)
      contract = JSON.parse(File.read(File.join(root, "Configurations/LocalizationContract.json")))
      catalogs = %w[Localizable InfoPlist].to_h do |name|
        [name, JSON.parse(File.read(File.join(root, "KitchenMemory/Resources/#{name}.xcstrings")))]
      end
      errors = policy_errors(contract)
      return errors unless errors.empty?
      errors = catalogs.flat_map do |name, catalog|
        catalog_errors(catalog, contract, metadata: name == "InfoPlist").map { |error| "#{name}: #{error}" }
      end
      resources = File.join(root, "KitchenMemory/Resources")
      launch_translations = contract.fetch("locales").to_h do |locale|
        path = File.join(resources, "#{locale}.lproj/LaunchScreen.strings")
        [locale, File.exist?(path) ? File.read(path) : nil]
      end
      errors.concat(launch_screen_errors(File.read(File.join(resources, "Base.lproj/LaunchScreen.storyboard")),
                                       launch_translations, contract.fetch("locales")))
      sources = Dir.glob(File.join(root, "KitchenMemory/**/*.swift")).to_h { |path| [path, File.read(path)] }
      errors.concat(source_errors(sources, catalogs.fetch("Localizable").fetch("strings"), contract.fetch("retainedKeys"), contract.fetch("literalExceptions")))
      errors.concat(default_name_errors(sources))
      framework_paths = Dir.glob(File.join(root, KitchenKitPackage::PATH, "**/*"))
      framework_sources = framework_paths.grep(/\.swift\z/).to_h { |path| [path, File.read(path)] }
      errors.concat(framework_errors(framework_sources, framework_paths))
      errors
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    errors = KitchenMemory::LocalizationContract.validate(File.expand_path("..", __dir__))
    abort errors.join("\n") unless errors.empty?
    puts "Validated localization catalogs, generated-key usage, and documented historical retention."
  rescue JSON::ParserError, KeyError, Errno::ENOENT => error
    abort "Localization contract error: #{error.message}"
  end
end
