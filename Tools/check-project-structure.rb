#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "json"
require "optparse"
require_relative "kitchenkit-package"
require "rexml/document"
require "rexml/xpath"

module KitchenMemory
  module ProjectStructure
    APP_CONFIGURATIONS = %w[
      Debug
      Develop
      Testing
      Production
      ProductionTesting
    ].freeze
    TARGET_TYPES = {
      "KitchenMemory" => "com.apple.product-type.application",
      "KitchenMemoryTests" => "com.apple.product-type.bundle.unit-test",
      "KitchenMemoryUITests" => "com.apple.product-type.bundle.ui-testing",
    }.freeze
    TARGET_PLATFORMS = {
      "KitchenMemory" => %w[iphoneos iphonesimulator macosx],
      "KitchenMemoryTests" => %w[iphoneos iphonesimulator macosx],
      "KitchenMemoryUITests" => %w[iphoneos iphonesimulator macosx],
    }.freeze
    IOS_COMPATIBILITY_EXCLUSIONS = {
      "SUPPORTS_MACCATALYST" => "NO",
      "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD" => "NO",
      "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD" => "NO"
    }.freeze
    UI_TEST_HOSTS = {
      "TEST_TARGET_NAME[sdk=iphoneos*]" => "KitchenMemory",
      "TEST_TARGET_NAME[sdk=iphonesimulator*]" => "KitchenMemory",
      "TEST_TARGET_NAME[sdk=macosx*]" => "KitchenMemory"
    }.freeze
    HOSTED_TEST_SETTINGS = {
      "BUNDLE_LOADER" => "$(TEST_HOST)",
      "TEST_HOST" => "$(BUILT_PRODUCTS_DIR)/KitchenMemory.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/KitchenMemory"
    }.freeze
    PACKAGE_TEST = {
      "containerPath" => KitchenKitPackage::CONTAINER, "identifier" => "KitchenKitTests", "name" => "KitchenKitTests"
    }.freeze
    PROJECT_CONFIGURATION_FILES = APP_CONFIGURATIONS.to_h do |configuration|
      [configuration, "#{configuration}.xcconfig"]
    end.freeze
    PROJECT_BUILD_SETTINGS = {
      "MERGED_BINARY_TYPE" => "none",
      "MACOSX_DEPLOYMENT_TARGET" => "27.0",
      "IPHONEOS_DEPLOYMENT_TARGET" => "27.0"
    }.freeze
    APP_FILE_CONTRACTS = {
      "KitchenMemory" => {
        info_plist_settings: {
          "GENERATE_INFOPLIST_FILE" => "YES",
          "INFOPLIST_FILE[sdk=iphoneos*]" => "KitchenMemory/Resources/Info-iOS.plist",
          "INFOPLIST_FILE[sdk=iphonesimulator*]" => "KitchenMemory/Resources/Info-iOS.plist",
          "INFOPLIST_FILE[sdk=macosx*]" => "KitchenMemory/Resources/Info-macOS.plist",
          "INFOPLIST_KEY_CFBundleDisplayName" => "KitchenMemory",
          "INFOPLIST_KEY_LSApplicationCategoryType" => "public.app-category.food-and-drink",
          "INFOPLIST_KEY_NSHumanReadableCopyright" =>
            "Copyright © 2026 Kitchen Memory Project contributors."
        },
        capability_settings: {
          "ENABLE_APP_SANDBOX[sdk=macosx*]" => "YES",
          "ENABLE_OUTGOING_NETWORK_CONNECTIONS[sdk=macosx*]" => "YES",
          "ENABLE_USER_SELECTED_FILES[sdk=macosx*]" => "readwrite"
        },
        production_entitlements: {
          "CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]" => "KitchenMemory/Resources/KitchenMemory-iOS.entitlements",
          "CODE_SIGN_ENTITLEMENTS[sdk=iphonesimulator*]" => "KitchenMemory/Resources/KitchenMemory-iOS.entitlements",
          "CODE_SIGN_ENTITLEMENTS[sdk=macosx*]" => "KitchenMemory/Resources/KitchenMemory-macOS.entitlements"
        },
        testing_entitlements: {}
      }
    }.freeze
    APP_BUNDLE_IDENTIFIERS = {
      "Develop" => "net.ctwelve.dev.KitchenMemory"
    }.freeze
    PRODUCTION_BUNDLE_IDENTIFIER = "net.ctwelve.KitchenMemory"
    SYNCHRONIZED_GROUPS = {
      "KitchenMemory" => ["KitchenMemory"],
      "KitchenMemoryTests" => ["KitchenMemoryTests"],
      "KitchenMemoryUITests" => ["KitchenMemoryUITests"],
    }.freeze
    PLATFORM_INFO_EXCEPTIONS = {
      "KitchenMemory" => "KitchenMemory"
    }.freeze
    APPLICATION_MEMBERSHIP_EXCEPTIONS = %w[Resources/Info-iOS.plist Resources/Info-macOS.plist].freeze
    IOS_ONLY_LAUNCH_RESOURCES = [
      "/Localized: Resources/LaunchScreen.storyboard",
      "Resources/LaunchScreenAssets.xcassets"
    ].freeze
    APPLICATION_SWIFT_SOURCE_HOMES = %w[
      KitchenMemory/Interface/Composition/
      KitchenMemory/Interface/CookingSession/
      KitchenMemory/Interface/CookingTimers/
      KitchenMemory/Interface/Integrations/
      KitchenMemory/Interface/Planning/
      KitchenMemory/Interface/RecipeLibrary/
      KitchenMemory/Interface/Settings/
      KitchenMemory/Interface/Startup/
      KitchenMemory/Interface/PlatformAdapters/
      KitchenMemory/Interface/SharedPresentation/
      KitchenMemory/Interface/Samples/
      KitchenMemory/Modules/Composition/
      KitchenMemory/Modules/CookingSession/
      KitchenMemory/Modules/CookingTimers/
      KitchenMemory/Modules/Integrations/
      KitchenMemory/Modules/Planning/
      KitchenMemory/Modules/SmartFolders/
      KitchenMemory/Modules/RecipeLibrary/
      KitchenMemory/Modules/Settings/
      KitchenMemory/Modules/Startup/
      KitchenMemory/Modules/PlatformAdapters/
      KitchenMemory/Modules/SharedPresentation/
      KitchenMemory/Modules/Samples/
    ].freeze
    KITCHEN_KIT_SWIFT_SOURCE_HOMES = %w[
      KitchenKit/Libraries/KitchenDocuments/Interface/
      KitchenKit/Libraries/KitchenEvidence/Interface/
      KitchenKit/Interface/Domain/
      KitchenKit/Interface/Import/
      KitchenKit/Interface/Logic/
      KitchenKit/Interface/Persistence/
      KitchenKit/Modules/Domain/
      KitchenKit/Modules/Import/
      KitchenKit/Modules/Logic/
      KitchenKit/Modules/Persistence/
    ].freeze
    FRAMEWORK_IMPORT = %r{
      (?:^|;)\s*
      (?:(?:private|fileprivate|internal|package|public)\s+)?
      (?:@\w+(?:\([^)]*\))?\s+)*
      import\s+
      (?:(?:class|enum|func|let|protocol|struct|typealias|var)\s+)?
      (\w+)(?:\.|\s|$)
    }x.freeze
    OBSOLETE_PROJECT_METADATA = [
      "KitchenMemory iOS",
      "KitchenMemory macOS",
      "KitchenMemoryIOS",
      "KitchenMemoryMacOS"
    ].freeze
    NON_PRODUCT_TOOLS = %w[
      CloudKitSchema
      CloudKitProductionSchemaAdmin
      SessionCloudKitAcceptance
      CookingSessionPrototype
      PrimaryScreenPrototype
    ].freeze
    SHARED_SOURCE_INFO_PLIST_KEYS = %w[
      KitchenMemoryCloudKitContainerIdentifier
    ].freeze
    IOS_INFO_PLIST_KEYS = %w[
      NSCameraUsageDescription
      UIBackgroundModes
      BGTaskSchedulerPermittedIdentifiers
      UIApplicationSceneManifest
      UIApplicationSupportsIndirectInputEvents
      UILaunchStoryboardName
      UISupportedInterfaceOrientations~ipad
      UISupportedInterfaceOrientations~iphone
    ].freeze
    TEST_PREBUILD_PHASES = {
      "KitchenMemoryTests" => "Embed Localization Catalog Contract"
    }.freeze
    PLANS = {
      "KitchenKit.xctestplan" => %w[KitchenKitTests],
      "KitchenMemory.xctestplan" => %w[KitchenMemoryTests KitchenMemoryUITests],
      "KitchenMemoryCloud.xctestplan" => %w[KitchenMemoryTests KitchenMemoryUITests]
    }.freeze
    PLAN_POLICIES = {
      "KitchenKit.xctestplan" => {
        configuration: "Test Scheme Action",
        parallel_targets: %w[KitchenKitTests],
        variable_expansion_target: "KitchenKitTests",
        environment_variables: [{
          "key" => "PACKAGE_RESOURCE_BUNDLE_PATH",
          "value" => "$(BUILT_PRODUCTS_DIR)"
        }]
      },
      "KitchenMemoryCloud.xctestplan" => {
        configuration: "Test Scheme Action",
        parallel_targets: [],
        variable_expansion_target: "KitchenMemory"
      },
      "KitchenMemory.xctestplan" => {
        configuration: "Test Scheme Action",
        disabled_targets: %w[KitchenMemoryUITests],
        parallel_targets: [],
        variable_expansion_target: "KitchenMemory"
      }
    }.freeze
    SCHEME_ACTION_CONFIGURATIONS = {
      "KitchenMemory Release" => {
        "TestAction" => "ProductionTesting",
        "LaunchAction" => "ProductionTesting",
        "ProfileAction" => "Production",
        "AnalyzeAction" => "ProductionTesting",
        "ArchiveAction" => "Production"
      },
      "KitchenKitCoverage" => {
        "TestAction" => "Debug",
        "LaunchAction" => "Debug",
        "ProfileAction" => "Production",
        "AnalyzeAction" => "Testing",
        "ArchiveAction" => "Production"
      },
      "KitchenMemory" => {
        "TestAction" => "Testing",
        "LaunchAction" => "Develop",
        "ProfileAction" => "Production",
        "AnalyzeAction" => "Testing",
        "ArchiveAction" => "Production"
      }
    }.freeze
    SCHEMES = {
      "KitchenMemory Release" => {
        product: "KitchenMemory",
        plan: "KitchenMemoryCloud.xctestplan",
        runnable: true
      },
      "KitchenKitCoverage" => {
        product: "KitchenKit",
        plan: "KitchenKit.xctestplan",
        runnable: false
      },
      "KitchenMemory" => {
        product: "KitchenMemory",
        plan: "KitchenMemory.xctestplan",
        additional_plans: %w[KitchenMemoryCloud.xctestplan],
        runnable: true
      }
    }.freeze
    OBJECT_HEADER = /\A([\t ]*)([0-9A-F]+) \/\* (.*?) \*\/ = \{[\t ]*\z/.freeze

    class ContractError < StandardError; end

    module_function

    def validate(project_contents:, schemes:, plans:)
      validate_obsolete_project_metadata(project_contents)
      validate_non_product_tool_exclusion(project_contents)
      objects = parse_objects(project_contents)
      validate_project_configurations(objects, parse_file_references(project_contents))
      targets = validate_targets(objects)
      validate_hosted_framework_linkage(project_contents, objects, targets)
      validate_test_prebuild_phases(objects, targets)
      configurations = validate_configurations(objects, targets)
      validate_platforms(configurations)
      validate_hosted_tests(configurations.fetch("KitchenMemoryTests"))
      validate_ui_test_hosts(configurations.fetch("KitchenMemoryUITests"))
      validate_app_file_settings(configurations)
      validate_synchronized_groups(objects, targets)

      normalized_plans = normalize_files(plans)
      normalized_schemes = normalize_files(schemes, ".xcscheme")
      validate_plans(normalized_plans, targets)
      validate_schemes(normalized_schemes, normalized_plans, targets)

      {
        target_count: targets.length,
        scheme_count: normalized_schemes.length,
        plan_count: normalized_plans.length
      }
    end

    def validate_obsolete_project_metadata(project_contents)
      obsolete_name = OBSOLETE_PROJECT_METADATA.find do |name|
        project_contents.include?(name)
      end
      return unless obsolete_name

      raise ContractError, "obsolete Xcode target metadata remains: #{obsolete_name}"
    end

    def validate_non_product_tool_exclusion(project_contents)
      included_tool = NON_PRODUCT_TOOLS.find { |tool| project_contents.include?(tool) }
      return unless included_tool

      raise ContractError, "non-product tool must remain outside the Xcode project: #{included_tool}"
    end

    def validate_repository(root)
      project_path = File.join(root, "KitchenMemory.xcodeproj", "project.pbxproj")
      scheme_pattern = File.join(root, "{KitchenMemory.xcodeproj,#{KitchenKitPackage::WORKSPACE}}/xcshareddata/xcschemes/*.xcscheme")
      plan_pattern = File.join(root, "{,#{KitchenKitPackage::TESTS}/}*.xctestplan")
      schemes = Dir[scheme_pattern].each_with_object({}) { |path, result| result[path] = File.read(path) }
      plans = Dir[plan_pattern].each_with_object({}) { |path, result| result[path] = File.read(path) }
      validate_info_plist_sources(
        ios_contents: File.read(File.join(root, "KitchenMemory", "Resources", "Info-iOS.plist")),
        macos_contents: File.read(File.join(root, "KitchenMemory", "Resources", "Info-macOS.plist"))
      )
      checkouts = File.dirname(File.join(root, KitchenKitPackage::PATH))
      validate_application_source_taxonomy(
        application_sources: swift_sources(root, "KitchenMemory"),
        kitchen_kit_sources: %w[Interface Modules Libraries].flat_map do |dir|
          swift_sources(checkouts, "KitchenKit/#{dir}").to_a
        end.to_h
      )

      contents = File.read(project_path)
      unless File.file?(File.join(root, KitchenKitPackage::PATH, "Package.swift"))
        raise ContractError, "Resolve the locked sources with ruby Tools/kitchenkit-package.rb --resolve."
      end
      workspace = File.read(File.join(root, KitchenKitPackage::WORKSPACE, "contents.xcworkspacedata"))
      locations = REXML::XPath.match(REXML::Document.new(workspace), "//FileRef").map { |ref| ref.attributes["location"] }
      unless locations == ["group:../../#{KitchenKitPackage::PATH}"] && !contents.include?("KitchenKit.xctestplan")
        raise ContractError, "Only the standalone workspace may own KitchenKit source tests"
      end
      validate_package_linkage(contents, KitchenKitPackage.revision)
      validate(project_contents: contents, schemes: schemes, plans: plans)
    end

    def validate_package_linkage(contents, revision)
      objects = parse_objects(contents)
      targets = validate_targets(objects)
      undo = objects.values.select do |object|
        object[:isa] == "XCRemoteSwiftPackageReference" &&
          property(object[:body], "repositoryURL") == "https://github.com/Folio-Suite/UndoKit"
      end
      unless undo.one? && property(undo.first[:body], "kind") == "upToNextMinorVersion" &&
             property(undo.first[:body], "minimumVersion") == "1.1.0"
        raise ContractError, "expected UndoKit 1.1.x starting at 1.1.0"
      end
      packages = objects.values.select do |object|
        object[:isa] == "XCRemoteSwiftPackageReference" && property(object[:body], "repositoryURL") == KitchenKitPackage::URL
      end
      local = objects.values.any? do |object|
        object[:isa] == "XCLocalSwiftPackageReference" && File.basename(property(object[:body], "relativePath").to_s) == "KitchenKit"
      end
      project = objects.values.find { |object| object[:isa] == "PBXProject" }
      unless packages.one? && !local && project && reference_ids(project[:body], "packageReferences").include?(packages.first[:id]) &&
             property(packages.first[:body], "kind") == "revision" && property(packages.first[:body], "revision") == revision
        raise ContractError, "expected one remote KitchenKit package at the locked revision"
      end

      products = objects.values.select do |object|
        object[:isa] == "XCSwiftPackageProductDependency" && property(object[:body], "productName") == "KitchenKit" &&
          reference_id(property(object[:body], "package")) == packages.first[:id]
      end.map { |object| object[:id] }
      builds = contents.scan(/([0-9A-F]+) \/\*[^\n]*?\*\/ = \{isa = PBXBuildFile; productRef = ([0-9A-F]+)/).to_h
      %w[KitchenMemory KitchenMemoryTests].each do |name|
        body = targets.fetch(name)[:body]
        dependencies = reference_ids(body, "packageProductDependencies") & products
        phases = reference_ids(body, "buildPhases").map { |id| objects.fetch(id) }
        linked = phases.select { |phase| phase[:isa] == "PBXFrameworksBuildPhase" }
                       .flat_map { |phase| reference_ids(phase[:body], "files") }
                       .map { |id| builds[id] }.select { |id| products.include?(id) }
        next if dependencies.size == 1 && linked == dependencies

        raise ContractError, "#{name} must declare and link one product from the remote KitchenKit package"
      end
    end

    def swift_sources(root, directory)
      pattern = File.join(root, directory, "**", "*.swift")
      Dir[pattern].to_h do |path|
        [path.delete_prefix("#{root}/"), File.read(path)]
      end
    end

    def validate_application_source_taxonomy(application_sources:, kitchen_kit_sources:)
      unexpected_source = application_sources.keys.find do |path|
        path != "KitchenMemory/KitchenMemoryApp.swift" &&
          APPLICATION_SWIFT_SOURCE_HOMES.none? { |home| path.start_with?(home) }
      end
      if unexpected_source
        raise ContractError,
              "application Swift source must have an intentional presentation home: #{unexpected_source}"
      end

      unexpected_kitchen_kit_source = kitchen_kit_sources.keys.find do |path|
        KITCHEN_KIT_SWIFT_SOURCE_HOMES.none? { |home| path.start_with?(home) }
      end
      if unexpected_kitchen_kit_source
        raise ContractError,
              "KitchenKit Swift source must remain in an accepted responsibility: " \
              "#{unexpected_kitchen_kit_source}"
      end

      kitchen_kit_sources.each do |path, contents|
        imports = swift_code_without_comments_and_literals(contents).scan(FRAMEWORK_IMPORT).flatten
        if (imports & %w[AppKit SwiftUI UIKit]).any?
          raise ContractError, "presentation implementation must remain outside KitchenKit: #{path}"
        end
        next unless path.match?(%r{^KitchenKit/(?:(?:Interface|Modules)/Domain|Libraries)/})

        if (imports & %w[CoreData CloudKit SwiftData]).any?
          raise ContractError, "storage frameworks must remain outside Domain and private libraries: #{path}"
        end
      end
    end

    def swift_code_without_comments_and_literals(contents)
      code = +""
      index = 0
      block_comment_depth = 0
      string = nil

      while index < contents.length
        if block_comment_depth.positive?
          if contents[index, 2] == "/*"
            block_comment_depth += 1
            code << "  "
            index += 2
          elsif contents[index, 2] == "*/"
            block_comment_depth -= 1
            code << "  "
            index += 2
          else
            code << (contents[index] == "\n" ? "\n" : " ")
            index += 1
          end
          next
        end

        if string
          if contents[index, string.fetch(:closing).length] == string.fetch(:closing)
            code << " " * string.fetch(:closing).length
            index += string.fetch(:closing).length
            string = nil
          elsif string.fetch(:hashes).empty? && contents[index] == "\\"
            code << "  "
            index += 2
          else
            code << (contents[index] == "\n" ? "\n" : " ")
            index += 1
          end
          next
        end

        if contents[index, 2] == "//"
          line_end = contents.index("\n", index) || contents.length
          code << " " * (line_end - index)
          index = line_end
        elsif contents[index, 2] == "/*"
          block_comment_depth = 1
          code << "  "
          index += 2
        elsif (opening = contents[index..].match(/\A(#+)?("""|")/))
          hashes = opening[1].to_s
          quotes = opening[2]
          opening_length = hashes.length + quotes.length
          string = {closing: "#{quotes}#{hashes}", hashes: hashes}
          code << " " * opening_length
          index += opening_length
        else
          code << contents[index]
          index += 1
        end
      end

      code
    end

    def validate_info_plist_sources(ios_contents:, macos_contents:)
      ios_values = info_plist_values(ios_contents, "iOS")
      mac_values = info_plist_values(macos_contents, "macOS")
      assert_exact_names("source macOS Info.plist keys", mac_values.keys, SHARED_SOURCE_INFO_PLIST_KEYS)
      assert_exact_names(
        "source iOS Info.plist keys",
        ios_values.keys,
        SHARED_SOURCE_INFO_PLIST_KEYS + IOS_INFO_PLIST_KEYS
      )
      camera = ios_values.fetch("NSCameraUsageDescription")
      unless camera.name == "string" && !camera.text.to_s.strip.empty?
        raise ContractError, "source iOS Info.plist must explain the camera purpose"
      end
      background_modes = ios_values.fetch("UIBackgroundModes").elements.to_a.map(&:text)
      identifiers = ios_values.fetch("BGTaskSchedulerPermittedIdentifiers").elements.to_a.map(&:text)
      unless identifiers == ["net.ctwelve.KitchenMemory.maintenance"]
        raise ContractError, "source iOS Info.plist must register the records maintenance task"
      end
      return if background_modes == ["remote-notification", "fetch"]

      raise ContractError,
            "source iOS Info.plist UIBackgroundModes must contain remote-notification and fetch"
    end

    def info_plist_values(contents, platform)
      document = REXML::Document.new(contents)
      dictionary = REXML::XPath.first(document, "/plist/dict")
      raise ContractError, "source #{platform} Info.plist must contain a root dictionary" unless dictionary

      elements = dictionary.elements.to_a
      if elements.length.odd? || elements.each_slice(2).any? { |key, _value| key.name != "key" }
        raise ContractError, "source #{platform} Info.plist dictionary is malformed"
      end
      values = elements.each_slice(2).to_h { |key, value| [key.text, value] }
      unless values.length == elements.length / 2
        raise ContractError, "source #{platform} Info.plist keys must be unique"
      end

      values
    rescue REXML::ParseException => error
      raise ContractError, "source #{platform} Info.plist is malformed: #{error.message}"
    end

    def parse_objects(contents)
      lines = contents.lines
      objects = {}
      index = 0

      while index < lines.length
        line = lines[index].sub(/\r?\n\z/, "")
        header = OBJECT_HEADER.match(line)
        unless header
          index += 1
          next
        end

        indent = header[1]
        closing_line = "#{indent}};"
        cursor = index + 1
        body = []
        while cursor < lines.length && lines[cursor].sub(/\r?\n\z/, "") != closing_line
          body << lines[cursor]
          cursor += 1
        end
        raise ContractError, "unterminated project object #{header[2]}" if cursor == lines.length
        raise ContractError, "duplicate project object identifier #{header[2]}" if objects.key?(header[2])

        body_text = body.join
        objects[header[2]] = {
          id: header[2],
          comment: header[3],
          isa: property(body_text, "isa"),
          body: body_text
        }
        index = cursor + 1
      end

      objects
    end

    def validate_targets(objects)
      targets = {}
      objects.each_value do |object|
        next unless object[:isa] == "PBXNativeTarget"

        name = property(object[:body], "name")
        raise ContractError, "native target #{object[:id]} has no name" if name.to_s.empty?
        raise ContractError, "duplicate native target name #{name.inspect}" if targets.key?(name)

        targets[name] = object.merge(
          name: name,
          product_type: property(object[:body], "productType"),
          configuration_list_id: reference_id(property(object[:body], "buildConfigurationList")),
          synchronized_group_ids: reference_ids(
            object[:body],
            "fileSystemSynchronizedGroups"
          )
        )
      end

      assert_exact_names("native targets", targets.keys, TARGET_TYPES.keys)
      TARGET_TYPES.each do |name, expected_type|
        actual_type = targets.fetch(name)[:product_type]
        next if actual_type == expected_type

        raise ContractError,
              "#{name} must use product type #{expected_type.inspect}; found #{actual_type.inspect}"
      end
      targets
    end

    def validate_project_configurations(objects, file_references)
      projects = objects.each_value.select { |object| object[:isa] == "PBXProject" }
      raise ContractError, "project must contain exactly one PBXProject object" unless projects.length == 1

      list_id = reference_id(property(projects.first[:body], "buildConfigurationList"))
      records = configuration_records(objects, list_id, "project")
      assert_exact_names("project configurations", records.map { |record| record[:name] }, APP_CONFIGURATIONS)

      records.each do |record|
        body = objects.fetch(record[:id])[:body]
        reference = property(body, "baseConfigurationReference")
        reference_identifier = reference_id(reference)
        actual_path = file_references[reference_identifier]
        if reference.nil?
          anchor = objects[reference_id(property(body, "baseConfigurationReferenceAnchor"))]
          if anchor && anchor[:isa] == "PBXFileSystemSynchronizedRootGroup" &&
              property(anchor[:body], "path") == "Configurations" &&
              property(anchor[:body], "sourceTree") == "<group>"
            actual_path = property(body, "baseConfigurationReferenceRelativePath")
          end
        end
        expected_path = PROJECT_CONFIGURATION_FILES.fetch(record[:name])
        next if actual_path == expected_path

        raise ContractError,
              "project #{record[:name]} must use #{expected_path}; found #{actual_path.inspect}"
      end

      records.each do |record|
        PROJECT_BUILD_SETTINGS.each do |setting, expected_value|
          actual_value = record[:settings][setting]
          next if actual_value == expected_value

          raise ContractError,
                "project #{record[:name]} must set #{setting} to #{expected_value}; " \
                "found #{actual_value.inspect}"
        end
      end
    end

    def validate_hosted_framework_linkage(contents, objects, targets)
      framework_ids = parse_file_references(contents).select { |_id, path| path == "KitchenKit.framework" }.keys
      build_file_ids = contents.scan(/([0-9A-F]+)\s+\/\*[^\n]*?\*\/\s*=\s*\{isa = PBXBuildFile; (?:fileRef|productRef) = ([0-9A-F]+)/)
        .map { |id, file_id| id if framework_ids.include?(file_id) }.compact
      phase_ids = reference_ids(targets.fetch("KitchenMemoryTests")[:body], "buildPhases")
      phase_ids.each do |id|
        phase = objects[id]
        next unless phase && phase[:isa] == "PBXFrameworksBuildPhase"
        next if (reference_ids(phase[:body], "files") & build_file_ids).empty?

        raise ContractError, "KitchenMemoryTests must link the same dynamic package as its host"
      end
    end

    def validate_test_prebuild_phases(objects, targets)
      TEST_PREBUILD_PHASES.each do |target_name, expected_name|
        phase_ids = reference_ids(targets.fetch(target_name)[:body], "buildPhases")
        matching_phase_ids = phase_ids.select do |identifier|
          phase = objects[identifier]
          phase && phase[:isa] == "PBXShellScriptBuildPhase" &&
            property(phase[:body], "name") == expected_name
        end
        unless matching_phase_ids.length == 1
          raise ContractError,
                "#{target_name} must contain exactly one #{expected_name.inspect} shell phase"
        end
        next if phase_ids.first == matching_phase_ids.first

        raise ContractError,
              "#{target_name} must run #{expected_name.inspect} before every product build phase"
      end
    end

    def validate_configurations(objects, targets)
      configurations = {}
      targets.each do |target_name, target|
        configurations[target_name] = configuration_records(
          objects,
          target[:configuration_list_id],
          target_name
        )
      end

      TARGET_TYPES.each_key do |target_name|
        names = configurations.fetch(target_name).map { |record| record[:name] }
        assert_exact_names("#{target_name} configurations", names, APP_CONFIGURATIONS)
        configurations.fetch(target_name).each do |record|
          %w[MACOSX_DEPLOYMENT_TARGET IPHONEOS_DEPLOYMENT_TARGET].each do |setting|
            value = record[:settings][setting]
            next if value.nil? || value == "$(inherited)" || value == "27.0"

            raise ContractError, "#{target_name} #{record[:name]} must inherit or set #{setting} to 27.0"
          end
        end
      end
      configurations
    end

    def configuration_records(objects, list_id, owner_name)
      list = objects[list_id]
      unless list && list[:isa] == "XCConfigurationList"
        raise ContractError, "#{owner_name} references missing configuration list #{list_id.inspect}"
      end

      ids = configuration_ids(list[:body])
      raise ContractError, "#{owner_name} has no build configurations" if ids.empty?
      if ids.uniq.length != ids.length
        raise ContractError, "#{owner_name} repeats a build configuration identifier"
      end

      records = ids.map do |identifier|
        configuration = objects[identifier]
        unless configuration && configuration[:isa] == "XCBuildConfiguration"
          raise ContractError, "#{owner_name} references missing build configuration #{identifier.inspect}"
        end

        {
          id: identifier,
          name: property(configuration[:body], "name"),
          settings: build_settings(configuration[:body])
        }
      end
      names = records.map { |record| record[:name] }
      duplicates = names.group_by { |name| name }.select { |_name, entries| entries.length > 1 }.keys
      unless duplicates.empty?
        raise ContractError, "#{owner_name} repeats build configuration #{duplicates.join(', ')}"
      end

      records
    end

    def validate_platforms(configurations)
      TARGET_PLATFORMS.each do |target_name, expected_platforms|
        configurations.fetch(target_name).each do |configuration|
          settings = configuration[:settings]
          actual_platforms = settings.fetch("SUPPORTED_PLATFORMS", "").split.sort
          next if actual_platforms == expected_platforms.sort

          raise ContractError,
                "#{target_name} #{configuration[:name]} must support only " \
                "#{expected_platforms.join(', ')}; found #{actual_platforms.join(', ')}"
        end
      end

      configurations.fetch("KitchenMemory").each do |configuration|
        IOS_COMPATIBILITY_EXCLUSIONS.each do |setting, expected_value|
          actual_value = configuration[:settings][setting]
          next if actual_value == expected_value

          raise ContractError,
                "KitchenMemory #{configuration[:name]} must set #{setting} to " \
                "#{expected_value}; found #{actual_value.inspect}"
        end
      end
    end

    def validate_ui_test_hosts(configurations)
      configurations.each do |configuration|
        actual_hosts = configuration[:settings].select do |setting, _value|
          setting.start_with?("TEST_TARGET_NAME")
        end
        next if actual_hosts == UI_TEST_HOSTS

        raise ContractError,
              "KitchenMemoryUITests #{configuration[:name]} must map every native SDK to KitchenMemory"
      end
    end

    def validate_hosted_tests(configurations)
      configurations.each do |configuration|
        actual_settings = configuration[:settings].select do |setting, _value|
          HOSTED_TEST_SETTINGS.key?(setting)
        end
        next if actual_settings == HOSTED_TEST_SETTINGS

        raise ContractError,
              "KitchenMemoryTests #{configuration[:name]} must be hosted by KitchenMemory"
      end
    end

    def validate_app_file_settings(configurations)
      APP_FILE_CONTRACTS.each do |target_name, contract|
        configurations.fetch(target_name).each do |configuration|
          settings = configuration[:settings]
          name = configuration[:name]
          actual_info_plist_settings = settings.select do |setting, _value|
            setting == "GENERATE_INFOPLIST_FILE" || setting.start_with?("INFOPLIST_")
          end
          unless actual_info_plist_settings == contract[:info_plist_settings]
            raise ContractError,
                  "#{target_name} #{name} must generate common bundle metadata and select " \
                  "the platform Info.plist adapters by SDK"
          end

          actual_capability_settings = settings.select do |setting, _value|
            setting.start_with?("ENABLE_APP_SANDBOX") ||
              setting.start_with?("ENABLE_OUTGOING_NETWORK_CONNECTIONS") ||
              setting.start_with?("ENABLE_USER_SELECTED_FILES")
          end
          unless actual_capability_settings == contract[:capability_settings]
            raise ContractError,
                  "#{target_name} #{name} must express macOS sandbox capabilities in build settings"
          end

          # Cloud re-signs the hosted test bundle with a different team. Only the
          # disposable production-test host may disable library validation.
          expected_runtime = name == "ProductionTesting" ? "NO" : "YES"
          unless settings["ENABLE_HARDENED_RUNTIME"] == expected_runtime
            raise ContractError,
                  "#{target_name} #{name} must set ENABLE_HARDENED_RUNTIME to #{expected_runtime}"
          end

          expected_entitlements = if %w[Testing ProductionTesting].include?(name)
                                    contract[:testing_entitlements]
                                  else
                                    contract[:production_entitlements]
                                  end
          actual_entitlements = settings.select do |setting, _value|
            setting.start_with?("CODE_SIGN_ENTITLEMENTS")
          end
          unless actual_entitlements == expected_entitlements
            raise ContractError,
                  "#{target_name} #{name} must select only the platform-appropriate entitlements"
          end

          expected_bundle_identifier = APP_BUNDLE_IDENTIFIERS.fetch(
            name,
            PRODUCTION_BUNDLE_IDENTIFIER
          )
          next if settings["PRODUCT_BUNDLE_IDENTIFIER"] == expected_bundle_identifier

          raise ContractError,
                "#{target_name} #{name} must use bundle identifier #{expected_bundle_identifier}"
        end
      end
    end

    def validate_synchronized_groups(objects, targets)
      groups = objects.each_value.select do |object|
        object[:isa] == "PBXFileSystemSynchronizedRootGroup"
      end
      groups_by_id = groups.to_h { |group| [group[:id], group] }
      groups_by_path = {}
      groups.each do |group|
        path = property(group[:body], "path")
        raise ContractError, "synchronized group #{group[:id]} has no path" if path.to_s.empty?
        raise ContractError, "duplicate synchronized group path #{path}" if groups_by_path.key?(path)

        groups_by_path[path] = group
      end
      # Xcode also uses synchronized root groups for navigator-only folders.
      # Build ownership is the target reference contract enforced below, not
      # the existence of a synchronized group in the project navigator.
      SYNCHRONIZED_GROUPS.each do |target_name, expected_paths_for_target|
        actual_paths = targets.fetch(target_name)[:synchronized_group_ids].map do |identifier|
          group = groups_by_id[identifier]
          raise ContractError, "#{target_name} references missing synchronized group #{identifier}" unless group

          property(group[:body], "path")
        end
        assert_exact_names(
          "#{target_name} synchronized groups",
          actual_paths,
          expected_paths_for_target
        )
      end

      referenced_exception_ids = []
      groups_by_path.each do |path, group|
        exception_ids = reference_ids(group[:body], "exceptions")
        expected_target_name = PLATFORM_INFO_EXCEPTIONS[path]
        if expected_target_name
          unless exception_ids.length == 1
            raise ContractError, "#{path} must contain exactly one Info.plist membership exception"
          end
          validate_info_exception(objects, exception_ids.first, targets.fetch(expected_target_name), path)
        elsif !exception_ids.empty?
          raise ContractError, "#{path} must not contain synchronized membership exceptions"
        end
        referenced_exception_ids.concat(exception_ids)
      end

      exception_ids = objects.each_value.each_with_object([]) do |object, result|
        result << object[:id] if object[:isa] == "PBXFileSystemSynchronizedBuildFileExceptionSet"
      end
      assert_exact_names(
        "synchronized membership exception sets",
        exception_ids,
        referenced_exception_ids
      )
    end

    def validate_info_exception(objects, identifier, target, group_path)
      exception = objects[identifier]
      unless exception && exception[:isa] == "PBXFileSystemSynchronizedBuildFileExceptionSet"
        raise ContractError, "#{group_path} references missing membership exception #{identifier}"
      end
      members = list_values(exception[:body], "membershipExceptions")
      unless members == APPLICATION_MEMBERSHIP_EXCEPTIONS
        raise ContractError,
              "#{group_path} exception must contain only the two source Info.plists"
      end
      expected_filters = IOS_ONLY_LAUNCH_RESOURCES.to_h { |path| [path, ["ios"]] }
      actual_filters = platform_filters(exception[:body])
      unless actual_filters == expected_filters
        raise ContractError,
              "#{group_path} exception must define the exact iOS-only launch resource filters"
      end

      actual_target_id = reference_id(property(exception[:body], "target"))
      return if actual_target_id == target[:id]

      raise ContractError, "#{group_path} Info.plist exception must belong to #{target[:name]}"
    end

    def platform_filters(body)
      dictionary = body.match(
        /^[\t ]*platformFiltersByRelativePath = \{\r?\n(?<entries>.*?)^[\t ]*\};/m
      )
      return {} unless dictionary

      dictionary[:entries].scan(
        /^[\t ]*(?:"(?<quoted>[^"]+)"|(?<plain>[^=\s]+))[\t ]*= \((?<values>.*?)\);/m
      ).each_with_object({}) do |(quoted, plain, values), result|
        result[quoted || plain] = values.scan(/(?:"([^"]+)"|([^,\s]+)),/).map do |quoted_value, plain_value|
          quoted_value || plain_value
        end
      end
    end

    def validate_plans(plans, targets)
      assert_exact_names("test plans", plans.keys, PLANS.keys)
      targets_by_id = targets.each_value.each_with_object({}) do |target, result|
        result[target[:id]] = target
      end

      PLANS.each do |filename, expected_target_names|
        begin
          plan = JSON.parse(plans.fetch(filename))
        rescue JSON::ParserError => error
          raise ContractError, "#{filename} is not valid JSON: #{error.message}"
        end

        unless plan["version"] == 1
          raise ContractError, "#{filename} must use test plan format version 1"
        end
        policy = PLAN_POLICIES.fetch(filename)
        plan_configurations = plan.fetch("configurations", [])
        configuration_names = plan_configurations.map { |entry| entry["name"] }
        unless configuration_names == [policy[:configuration]]
          raise ContractError,
                "#{filename} must contain only configuration #{policy[:configuration].inspect}"
        end
        unless plan_configurations.first["options"] == {}
          raise ContractError, "#{filename} configuration options must remain empty"
        end
        expected_default_options = {
          "performanceAntipatternCheckerEnabled" => true
        }
        if policy[:variable_expansion_target] == "KitchenKitTests"
          expected_default_options["targetForVariableExpansion"] = PACKAGE_TEST
        elsif policy[:variable_expansion_target]
          expansion_target = targets.fetch(policy[:variable_expansion_target])
          expected_default_options["targetForVariableExpansion"] = {
            "containerPath" => "container:KitchenMemory.xcodeproj",
            "identifier" => expansion_target[:id],
            "name" => expansion_target[:name]
          }
        end
        if policy[:environment_variables]
          expected_default_options["environmentVariableEntries"] = policy[:environment_variables]
        end
        unless plan.fetch("defaultOptions", {}) == expected_default_options
          detail = if policy[:variable_expansion_target]
                     " and expand variables against #{policy[:variable_expansion_target]}"
                   else
                     " without an application variable-expansion target"
                   end
          detail += " and the package resource-bundle override" if policy[:environment_variables]
          raise ContractError, "#{filename} must retain Xcode's default diagnostics#{detail}"
        end

        test_targets = plan.fetch("testTargets", [])
        actual_target_names = test_targets.map { |entry| entry.dig("target", "name") }
        assert_exact_names("#{filename} test targets", actual_target_names, expected_target_names)

        parallel_targets = policy.fetch(:parallel_targets)
        test_targets.each do |entry|
          reference = entry.fetch("target", {})
          identifier = reference["identifier"]
          name = reference["name"]
          expected_enabled = !policy.fetch(:disabled_targets, []).include?(name)
          unless entry.fetch("enabled", true) == expected_enabled
            expectation = expected_enabled ? "enabled" : "disabled"
            raise ContractError, "#{filename} target #{name} must remain #{expectation}"
          end
          executes_in_parallel = entry["parallelizable"] == true
          expected_parallel = parallel_targets.include?(name)
          unless executes_in_parallel == expected_parallel
            expectation = expected_parallel ? "parallel" : "serial"
            raise ContractError, "#{filename} target #{name} must remain #{expectation}"
          end
          if name == "KitchenKitTests"
            raise ContractError, "#{filename} must reference the unhosted KitchenKit package tests" unless reference == PACKAGE_TEST
            next
          end
          target = targets_by_id[identifier]
          raise ContractError, "#{filename} references missing target identifier #{identifier.inspect}" unless target
          unless target[:name] == name
            raise ContractError,
                  "#{filename} target identifier #{identifier} names #{target[:name].inspect}, not #{name.inspect}"
          end
          unless reference["containerPath"] == "container:KitchenMemory.xcodeproj"
            raise ContractError, "#{filename} must reference container:KitchenMemory.xcodeproj"
          end
        end
      end
    end

    def validate_schemes(schemes, plans, targets)
      assert_exact_names("shared schemes", schemes.keys, SCHEMES.keys)
      targets_by_id = targets.each_value.each_with_object({}) do |target, result|
        result[target[:id]] = target
      end

      SCHEMES.each do |scheme_name, expected|
        document = parse_scheme(scheme_name, schemes.fetch(scheme_name))
        references = REXML::XPath.match(
          document,
          "/Scheme/TestAction/TestPlans/TestPlanReference"
        )
        expected_reference = "container:#{expected[:plan]}"
        expected_plans = [expected[:plan]] + expected.fetch(:additional_plans, [])
        actual_references = references.map { |reference| reference.attributes["reference"] }
        defaults = references.select { |reference| reference.attributes["default"] == "YES" }
        unless actual_references.sort == expected_plans.map { |plan| "container:#{plan}" }.sort &&
               defaults.length == 1 && defaults.first.attributes["reference"] == expected_reference
          raise ContractError,
                "#{scheme_name} must use #{expected_reference} as its only default test plan"
        end
        raise ContractError, "#{scheme_name} references missing plan #{expected[:plan]}" unless plans.key?(expected[:plan])
        test_action = REXML::XPath.first(document, "/Scheme/TestAction")
        if test_action&.attributes&.[]("shouldAutocreateTestPlan") == "YES"
          raise ContractError, "#{scheme_name} must not combine an explicit plan with automatic-plan creation"
        end

        validate_scheme_buildables(scheme_name, document, targets_by_id)
        build_names = REXML::XPath.match(
          document,
          "/Scheme/BuildAction/BuildActionEntries/BuildActionEntry/BuildableReference"
        ).map { |element| element.attributes["BlueprintName"] }
        expected_build_names = [expected[:product]]
        unless build_names == expected_build_names
          raise ContractError,
                "#{scheme_name} build action must contain only #{expected_build_names.join(', ')}; " \
                "found #{build_names.inspect}"
        end
        validate_scheme_action_membership(scheme_name, document)
        validate_scheme_action_configurations(scheme_name, document)
        if expected[:runnable]
          validate_scheme_runnable(scheme_name, document, "LaunchAction", expected[:product])
          validate_scheme_runnable(scheme_name, document, "ProfileAction", expected[:product])
        else
          validate_scheme_has_no_runnable(scheme_name, document, "LaunchAction")
          validate_scheme_has_no_runnable(scheme_name, document, "ProfileAction")
        end

        testable_references = REXML::XPath.match(
          document,
          "/Scheme/TestAction/Testables/TestableReference"
        )
        unless testable_references.empty?
          raise ContractError,
                "#{scheme_name} must leave test-target membership exclusively to #{expected[:plan]}"
        end
      end
    end

    def validate_scheme_action_membership(scheme_name, document)
      entries = REXML::XPath.match(
        document,
        "/Scheme/BuildAction/BuildActionEntries/BuildActionEntry"
      )
      raise ContractError, "#{scheme_name} must contain one build action entry" unless entries.length == 1

      expected_attributes = {
        "buildForTesting" => "YES",
        "buildForRunning" => "YES",
        "buildForProfiling" => "YES",
        "buildForArchiving" => "YES",
        "buildForAnalyzing" => "YES"
      }
      expected_attributes.each do |attribute, expected_value|
        actual_value = entries.first.attributes[attribute]
        next if actual_value == expected_value

        raise ContractError,
              "#{scheme_name} must set #{attribute} to #{expected_value}; found #{actual_value.inspect}"
      end
    end

    def validate_scheme_action_configurations(scheme_name, document)
      SCHEME_ACTION_CONFIGURATIONS.fetch(scheme_name).each do |action, expected_configuration|
        elements = REXML::XPath.match(document, "/Scheme/#{action}")
        unless elements.length == 1
          raise ContractError, "#{scheme_name} must contain exactly one #{action}"
        end
        actual_configuration = elements.first.attributes["buildConfiguration"]
        next if actual_configuration == expected_configuration

        raise ContractError,
              "#{scheme_name} #{action} must use #{expected_configuration}; " \
              "found #{actual_configuration.inspect}"
      end
    end

    def validate_scheme_runnable(scheme_name, document, action, expected_app)
      references = REXML::XPath.match(
        document,
        "/Scheme/#{action}/BuildableProductRunnable/BuildableReference"
      )
      names = references.map { |reference| reference.attributes["BlueprintName"] }
      return if names == [expected_app]

      raise ContractError,
            "#{scheme_name} #{action} must run only #{expected_app}; found #{names.inspect}"
    end

    def validate_scheme_has_no_runnable(scheme_name, document, action)
      references = REXML::XPath.match(
        document,
        "/Scheme/#{action}/BuildableProductRunnable/BuildableReference"
      )
      return if references.empty?

      raise ContractError, "#{scheme_name} #{action} must not declare a runnable product"
    end

    def validate_scheme_buildables(scheme_name, document, targets_by_id)
      REXML::XPath.match(document, "//BuildableReference").each do |reference|
        if reference.attributes["BlueprintName"] == "KitchenKit"
          unless reference.attributes["ReferencedContainer"] == KitchenKitPackage::CONTAINER &&
                 reference.attributes["BlueprintIdentifier"] == "KitchenKit"
            raise ContractError, "#{scheme_name} must build the KitchenKit package"
          end
          next
        end
        next unless reference.attributes["ReferencedContainer"] == "container:KitchenMemory.xcodeproj"

        identifier = reference.attributes["BlueprintIdentifier"]
        name = reference.attributes["BlueprintName"]
        target = targets_by_id[identifier]
        raise ContractError, "#{scheme_name} references missing target identifier #{identifier.inspect}" unless target
        next if target[:name] == name

        raise ContractError,
              "#{scheme_name} target identifier #{identifier} names #{target[:name].inspect}, not #{name.inspect}"
      end
    end

    def parse_scheme(name, contents)
      REXML::Document.new(contents)
    rescue REXML::ParseException => error
      raise ContractError, "#{name}.xcscheme is not valid XML: #{error.message}"
    end

    def parse_file_references(contents)
      contents.each_line.each_with_object({}) do |line, result|
        match = /\A[\t ]*([0-9A-F]+) \/\*.*?\*\/ = \{(.*?)\};[\t ]*\r?\n?\z/.match(line)
        next unless match
        next unless match[2].match?(/(?:\A|;[\t ]*)isa = PBXFileReference;/)

        path_match = /(?:\A|;[\t ]*)path = (.*?);/.match(match[2])
        result[match[1]] = unquote(path_match[1]) if path_match
      end
    end

    def normalize_files(files, extension = nil)
      files.each_with_object({}) do |(path, contents), result|
        name = extension ? File.basename(path, extension) : File.basename(path)
        raise ContractError, "duplicate file named #{name}" if result.key?(name)

        result[name] = contents
      end
    end

    def assert_exact_names(label, actual, expected)
      actual_counts = actual.each_with_object(Hash.new(0)) { |name, counts| counts[name] += 1 }
      missing = expected.reject { |name| actual_counts.key?(name) }
      unexpected = actual_counts.keys.reject { |name| expected.include?(name) }
      duplicates = actual_counts.select { |_name, count| count > 1 }.keys
      return if missing.empty? && unexpected.empty? && duplicates.empty? && actual.length == expected.length

      details = []
      details << "missing: #{missing.join(', ')}" unless missing.empty?
      details << "unexpected: #{unexpected.join(', ')}" unless unexpected.empty?
      details << "duplicate: #{duplicates.join(', ')}" unless duplicates.empty?
      raise ContractError, "#{label} must be exactly #{expected.join(', ')} (#{details.join('; ')})"
    end

    def property(body, name)
      body.each_line do |line|
        match = /\A[\t ]*#{Regexp.escape(name)}[\t ]*=[\t ]*(.*?);[\t ]*\r?\n?\z/.match(line)
        return unquote(match[1]) if match
      end
      nil
    end

    def reference_id(value)
      value.to_s[/\A[0-9A-F]+/]
    end

    def configuration_ids(body)
      block_lines(body, "buildConfigurations", "(", ");").each_with_object([]) do |line, result|
        identifier = line[/\A[\t ]*([0-9A-F]+)(?:[\t ]+\/\*.*?\*\/)?[\t ]*,?[\t ]*\r?\n?\z/, 1]
        result << identifier if identifier
      end
    end

    def reference_ids(body, name)
      block_lines(body, name, "(", ");").each_with_object([]) do |line, result|
        identifier = line[/\A[\t ]*([0-9A-F]+)(?:[\t ]+\/\*.*?\*\/)?[\t ]*,?[\t ]*\r?\n?\z/, 1]
        result << identifier if identifier
      end
    end

    def list_values(body, name)
      block_lines(body, name, "(", ");").each_with_object([]) do |line, result|
        value = line.strip.sub(/,[\t ]*\z/, "").sub(/[\t ]+\/\*.*?\*\/[\t ]*\z/, "")
        result << unquote(value) unless value.empty?
      end
    end

    def build_settings(body)
      block_lines(body, "buildSettings", "{", "};").each_with_object({}) do |line, result|
        match = /\A[\t ]*(.+?)[\t ]+=[\t ]+(.*?);[\t ]*\r?\n?\z/.match(line)
        next unless match

        result[unquote(match[1])] = unquote(match[2])
      end
    end

    def block_lines(body, name, opener, closer)
      lines = body.lines
      start_index = nil
      indent = nil
      lines.each_with_index do |line, index|
        match = /\A([\t ]*)#{Regexp.escape(name)}[\t ]*=[\t ]*#{Regexp.escape(opener)}[\t ]*\r?\n?\z/.match(line)
        next unless match

        start_index = index
        indent = match[1]
        break
      end
      return [] unless start_index

      result = []
      cursor = start_index + 1
      closing_line = "#{indent}#{closer}"
      while cursor < lines.length && lines[cursor].sub(/\r?\n\z/, "") != closing_line
        result << lines[cursor]
        cursor += 1
      end
      result
    end

    def unquote(value)
      stripped = value.to_s.strip
      return stripped unless stripped.start_with?("\"") && stripped.end_with?("\"")

      stripped[1...-1]
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  options = { root: File.expand_path("..", __dir__) }
  OptionParser.new do |arguments|
    arguments.banner = "Usage: check-project-structure.rb [options]"
    arguments.on("--root PATH", "Repository root; defaults to the parent of Tools") do |path|
      options[:root] = File.expand_path(path)
    end
  end.parse!

  begin
    result = KitchenMemory::ProjectStructure.validate_repository(options[:root])
    puts "Validated #{result[:target_count]} targets, #{result[:scheme_count]} shared schemes, " \
         "and #{result[:plan_count]} test plans."
  rescue KitchenMemory::ProjectStructure::ContractError, Errno::ENOENT => error
    warn "Project structure contract failed: #{error.message}"
    exit 1
  end
end
