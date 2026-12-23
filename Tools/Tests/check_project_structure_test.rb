#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "minitest/autorun"
require_relative "../check-project-structure"

class CheckProjectStructureTest < Minitest::Test
  def test_application_launch_action_uses_develop_configuration
    assert_equal(
      "Develop",
      KitchenMemory::ProjectStructure::SCHEME_ACTION_CONFIGURATIONS
        .fetch("KitchenMemory")
        .fetch("LaunchAction")
    )
  end

  class Fixture
    attr_reader :plans, :prebuild_phase_ids, :project, :schemes, :source_phase_ids, :target_ids

    def initialize(configuration_overrides = {})
      target_names = KitchenMemory::ProjectStructure::TARGET_TYPES.keys
      group_paths = KitchenMemory::ProjectStructure::SYNCHRONIZED_GROUPS.values.flatten.uniq
      @target_ids = identifier_map(target_names, 100).merge("KitchenKit" => "KitchenKit", "KitchenKitTests" => "KitchenKitTests")
      @configuration_list_ids = identifier_map(target_names, 1_000)
      @group_ids = identifier_map(group_paths, 300)
      @exception_ids = {"KitchenMemory" => format("%024X", 400)}
      @prebuild_phase_ids = identifier_map(
        KitchenMemory::ProjectStructure::TEST_PREBUILD_PHASES.keys,
        500
      )
      @source_phase_ids = identifier_map(
        KitchenMemory::ProjectStructure::TEST_PREBUILD_PHASES.keys,
        510
      )
      @project_configuration_list_id = format("%024X", 1_100)
      @project_configuration_ids = identifier_map(
        KitchenMemory::ProjectStructure::APP_CONFIGURATIONS,
        1_200
      )
      @configuration_file_ids = identifier_map(
        KitchenMemory::ProjectStructure::APP_CONFIGURATIONS,
        1_300
      )
      @configuration_ids = {}
      @configurations = default_configurations.merge(configuration_overrides)
      @project = build_project
      @plans = build_plans
      @schemes = build_schemes
    end

    private

    def identifier_map(names, offset)
      names.each_with_index.each_with_object({}) do |(name, index), result|
        result[name] = format("%024X", offset + index)
      end
    end

    def default_configurations
      KitchenMemory::ProjectStructure::TARGET_TYPES.keys.each_with_object({}) do |name, result|
        result[name] = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS
      end
    end

    def build_project
      target_objects = KitchenMemory::ProjectStructure::TARGET_TYPES.map do |name, product_type|
        group_references = KitchenMemory::ProjectStructure::SYNCHRONIZED_GROUPS.fetch(name).map do |path|
          "\t\t\t\t#{@group_ids.fetch(path)} /* #{path} */,\n"
        end.join
        phase_references = if @prebuild_phase_ids.key?(name)
                             <<~PHASES
				#{@prebuild_phase_ids.fetch(name)} /* Embed Localization Catalog Contract */,
				#{@source_phase_ids.fetch(name)} /* Sources */,
                             PHASES
                           else
                             ""
                           end
        <<~TARGET
		#{@target_ids.fetch(name)} /* #{name} */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = #{@configuration_list_ids.fetch(name)} /* Build configuration list for PBXNativeTarget "#{name}" */;
			buildPhases = (
#{phase_references}			);
			fileSystemSynchronizedGroups = (
#{group_references}			);
			name = "#{name}";
			productType = "#{product_type}";
		};
        TARGET
      end

      group_objects = @group_ids.map do |path, identifier|
        exception = @exception_ids[path]
        exceptions = if exception
                       <<~EXCEPTIONS
			exceptions = (
				#{exception} /* Info.plist exception for #{path} */,
			);
                       EXCEPTIONS
                     else
                       ""
                     end
        <<~GROUP
		#{identifier} /* #{path} */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
#{exceptions}			path = #{path};
		};
        GROUP
      end

      exception_objects = @exception_ids.map do |path, identifier|
        target_name = KitchenMemory::ProjectStructure::PLATFORM_INFO_EXCEPTIONS.fetch(path)
        <<~EXCEPTION
		#{identifier} /* Info.plist exception for #{path} */ = {
			isa = PBXFileSystemSynchronizedBuildFileExceptionSet;
				membershipExceptions = (
#{KitchenMemory::ProjectStructure::APPLICATION_MEMBERSHIP_EXCEPTIONS.map { |member| "\t\t\t\t\t#{member},\n" }.join}
				);
				platformFiltersByRelativePath = {
#{KitchenMemory::ProjectStructure::IOS_ONLY_LAUNCH_RESOURCES.map { |path| "\t\t\t\t\t#{path.include?(" ") ? path.inspect : path} = (\n\t\t\t\t\t\tios,\n\t\t\t\t\t);\n" }.join}
				};
				target = #{@target_ids.fetch(target_name)} /* #{target_name} */;
		};
        EXCEPTION
      end

      prebuild_phase_objects = @prebuild_phase_ids.map do |target_name, identifier|
        <<~PHASE
		#{identifier} /* Embed Localization Catalog Contract */ = {
			isa = PBXShellScriptBuildPhase;
			name = "#{KitchenMemory::ProjectStructure::TEST_PREBUILD_PHASES.fetch(target_name)}";
		};
        PHASE
      end
      source_phase_objects = @source_phase_ids.map do |_target_name, identifier|
        <<~PHASE
		#{identifier} /* Sources */ = {
			isa = PBXSourcesBuildPhase;
		};
        PHASE
      end

      configuration_objects = []
      configuration_list_objects = []
      next_identifier = 2_000
      @configurations.each do |target_name, configuration_names|
        ids = configuration_names.map do |configuration_name|
          next_identifier += 1
          identifier = format("%024X", next_identifier)
          (@configuration_ids[target_name] ||= []) << identifier
          settings = configuration_settings(target_name, configuration_name)
          configuration_objects << <<~CONFIGURATION
		#{identifier} /* #{configuration_name} configuration for PBXNativeTarget "#{target_name}" */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
#{settings}			};
			name = #{configuration_name};
		};
          CONFIGURATION
          identifier
        end

        references = ids.zip(configuration_names).map do |identifier, configuration_name|
          "\t\t\t\t#{identifier} /* #{configuration_name} configuration for PBXNativeTarget \"#{target_name}\" */,\n"
        end.join
        configuration_list_objects << <<~LIST
		#{@configuration_list_ids.fetch(target_name)} /* Build configuration list for PBXNativeTarget "#{target_name}" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
#{references}			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Debug;
		};
        LIST
      end

      project_configuration_objects = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS.map do |name|
        identifier = @project_configuration_ids.fetch(name)
        file_identifier = @configuration_file_ids.fetch(name)
        <<~CONFIGURATION
		#{identifier} /* #{name} configuration for PBXProject "KitchenMemory" */ = {
			isa = XCBuildConfiguration;
			baseConfigurationReference = #{file_identifier} /* #{name}.xcconfig */;
			buildSettings = {
				MERGED_BINARY_TYPE = none;
				MACOSX_DEPLOYMENT_TARGET = 27.0;
				IPHONEOS_DEPLOYMENT_TARGET = 27.0;
			};
			name = #{name};
		};
        CONFIGURATION
      end
      project_configuration_references = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS.map do |name|
        "\t\t\t\t#{@project_configuration_ids.fetch(name)} /* #{name} configuration for PBXProject \"KitchenMemory\" */,\n"
      end.join
      project_configuration_list = <<~LIST
		#{@project_configuration_list_id} /* Build configuration list for PBXProject "KitchenMemory" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
#{project_configuration_references}			);
		};
      LIST
      project_object = <<~PROJECT
		#{format('%024X', 1_150)} /* Project object */ = {
			isa = PBXProject;
			buildConfigurationList = #{@project_configuration_list_id} /* Build configuration list for PBXProject "KitchenMemory" */;
		};
      PROJECT
      file_references = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS.map do |name|
        identifier = @configuration_file_ids.fetch(name)
        "\t\t#{identifier} /* #{name}.xcconfig */ = {isa = PBXFileReference; path = #{name}.xcconfig;};\n"
      end

      (
        target_objects + group_objects + exception_objects + prebuild_phase_objects +
          source_phase_objects + configuration_objects +
          configuration_list_objects + project_configuration_objects +
          [project_configuration_list, project_object] + file_references
      ).join
    end

    def configuration_settings(target_name, configuration_name)
      platforms = KitchenMemory::ProjectStructure::TARGET_PLATFORMS.fetch(target_name).join(" ")
      lines = ["\t\t\t\tSUPPORTED_PLATFORMS = \"#{platforms}\";\n"]
      if target_name == "KitchenMemory"
        KitchenMemory::ProjectStructure::IOS_COMPATIBILITY_EXCLUSIONS.each do |setting, value|
          lines << "\t\t\t\t#{setting} = #{value};\n"
        end
      end
      if target_name == "KitchenMemoryUITests"
        KitchenMemory::ProjectStructure::UI_TEST_HOSTS.each do |setting, value|
          lines << "\t\t\t\t\"#{setting}\" = \"#{value}\";\n"
        end
      end
      if target_name == "KitchenMemoryTests"
        KitchenMemory::ProjectStructure::HOSTED_TEST_SETTINGS.each do |setting, value|
          lines << "\t\t\t\t#{setting} = \"#{value}\";\n"
        end
      end
      contract = KitchenMemory::ProjectStructure::APP_FILE_CONTRACTS[target_name]
      if contract
        runtime = configuration_name == "ProductionTesting" ? "NO" : "YES"
        lines << "\t\t\t\tENABLE_HARDENED_RUNTIME = #{runtime};\n"
        contract[:info_plist_settings].each do |setting, value|
          rendered_setting = setting.include?("[") ? setting.inspect : setting
          rendered_value = value.match?(/\s/) ? value.inspect : value
          lines << "\t\t\t\t#{rendered_setting} = #{rendered_value};\n"
        end
        contract[:capability_settings].each do |setting, value|
          lines << "\t\t\t\t#{setting.inspect} = #{value};\n"
        end
        entitlements = if %w[Testing ProductionTesting].include?(configuration_name)
                         contract[:testing_entitlements]
                       else
                         contract[:production_entitlements]
                       end
        entitlements.each do |setting, path|
          lines << "\t\t\t\t\"#{setting}\" = \"#{path}\";\n"
        end
        bundle_identifier = KitchenMemory::ProjectStructure::APP_BUNDLE_IDENTIFIERS.fetch(
          configuration_name,
          KitchenMemory::ProjectStructure::PRODUCTION_BUNDLE_IDENTIFIER
        )
        lines << "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = #{bundle_identifier};\n"
      end
      lines.join
    end

    def build_plans
      KitchenMemory::ProjectStructure::PLANS.each_with_object({}) do |(filename, target_names), result|
        policy = KitchenMemory::ProjectStructure::PLAN_POLICIES.fetch(filename)
        default_options = {
          "performanceAntipatternCheckerEnabled" => true
        }
        if policy[:variable_expansion_target]
          target_name = policy[:variable_expansion_target]
          default_options["targetForVariableExpansion"] = {
            "containerPath" => target_name == "KitchenKitTests" ? KitchenMemory::KitchenKitPackage::CONTAINER : "container:KitchenMemory.xcodeproj",
            "identifier" => @target_ids.fetch(target_name),
            "name" => target_name
          }
        end
        if policy[:environment_variables]
          default_options["environmentVariableEntries"] = policy[:environment_variables]
        end
        result[filename] = JSON.pretty_generate(
          "configurations" => [
            {
              "id" => "00000000-0000-0000-0000-000000000000",
              "name" => policy[:configuration],
              "options" => {}
            }
          ],
          "defaultOptions" => default_options,
          "testTargets" => target_names.map do |target_name|
            entry = {
              "target" => {
                "containerPath" => target_name == "KitchenKitTests" ? KitchenMemory::KitchenKitPackage::CONTAINER : "container:KitchenMemory.xcodeproj",
                "identifier" => @target_ids.fetch(target_name),
                "name" => target_name
              }
            }
            entry["enabled"] = false if filename == "KitchenMemory.xctestplan" && target_name == "KitchenMemoryUITests"
            entry["parallelizable"] = true if policy.fetch(:parallel_targets).include?(target_name)
            entry
          end,
          "version" => 1
        )
      end
    end

    def build_schemes
      KitchenMemory::ProjectStructure::SCHEMES.each_with_object({}) do |(name, expectation), result|
        product = expectation.fetch(:product)
        plan = expectation.fetch(:plan)
        additional_plans = expectation.fetch(:additional_plans, []).map do |extra|
          %(<TestPlanReference reference="container:#{extra}"/>)
        end.join("\n")
        action_configurations = KitchenMemory::ProjectStructure::SCHEME_ACTION_CONFIGURATIONS.fetch(name)
        runnable = if expectation[:runnable]
                     <<~RUNNABLE
                       <BuildableProductRunnable>
                         <BuildableReference
                           BlueprintIdentifier="#{@target_ids.fetch(product)}"
                           BlueprintName="#{product}"
                           ReferencedContainer="#{product == "KitchenKit" ? KitchenMemory::KitchenKitPackage::CONTAINER : "container:KitchenMemory.xcodeproj"}"/>
                       </BuildableProductRunnable>
                     RUNNABLE
                   else
                     ""
                   end
        result["#{name}.xcscheme"] = <<~SCHEME
          <?xml version="1.0" encoding="UTF-8"?>
          <Scheme>
            <BuildAction>
              <BuildActionEntries>
                <BuildActionEntry
                  buildForTesting="YES"
                  buildForRunning="YES"
                  buildForProfiling="YES"
                  buildForArchiving="YES"
                  buildForAnalyzing="YES">
                  <BuildableReference
                    BlueprintIdentifier="#{@target_ids.fetch(product)}"
                    BlueprintName="#{product}"
                    ReferencedContainer="#{product == "KitchenKit" ? KitchenMemory::KitchenKitPackage::CONTAINER : "container:KitchenMemory.xcodeproj"}"/>
                </BuildActionEntry>
              </BuildActionEntries>
            </BuildAction>
            <TestAction buildConfiguration="#{action_configurations.fetch('TestAction')}">
              <TestPlans>
                <TestPlanReference reference="container:#{plan}" default="YES"/>
                #{additional_plans}
              </TestPlans>
            </TestAction>
            <LaunchAction buildConfiguration="#{action_configurations.fetch('LaunchAction')}">
              #{runnable}
            </LaunchAction>
            <ProfileAction buildConfiguration="#{action_configurations.fetch('ProfileAction')}">
              #{runnable}
            </ProfileAction>
            <AnalyzeAction buildConfiguration="#{action_configurations.fetch('AnalyzeAction')}"/>
            <ArchiveAction buildConfiguration="#{action_configurations.fetch('ArchiveAction')}"/>
          </Scheme>
        SCHEME
      end
    end
  end

  def test_valid_native_project_structure_passes_with_discovered_identifiers
    fixture = Fixture.new

    result = validate(fixture)

    assert_equal 3, result[:target_count]
    assert_equal 3, result[:scheme_count]
    assert_equal 3, result[:plan_count]
    refute KitchenMemory::ProjectStructure::TARGET_TYPES.key?("KitchenKit")
    refute KitchenMemory::ProjectStructure::TARGET_TYPES.key?("KitchenKitTests")
  end

  def test_rejects_root_level_application_swift_source
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
        application_sources: {"KitchenMemory/LooseView.swift" => "import SwiftUI\n"},
        kitchen_kit_sources: {}
      )
    end

    assert_includes error.message, "intentional presentation home"
    assert_includes error.message, "KitchenMemory/LooseView.swift"
  end

  def test_accepts_interface_and_module_homes_with_root_application_entry
    KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
      application_sources: {
        "KitchenMemory/KitchenMemoryApp.swift" => "import SwiftUI\n",
        "KitchenMemory/Interface/Settings/Preferences.swift" => "import Foundation\n",
        "KitchenMemory/Modules/Settings/Preferences.swift" => "import Foundation\n"
      },
      kitchen_kit_sources: {
        "KitchenKit/Interface/Persistence/RecipeRepository.swift" => "import Foundation\n",
        "KitchenKit/Modules/Persistence/RecipeRecords.swift" => "import CoreData\n"
      }
    )
  end

  def test_rejects_swift_implementation_in_resources_or_legacy_homes
    %w[KitchenMemory/Resources/Provider.swift KitchenMemory/Features/Settings/Preferences.swift].each do |path|
      assert_contract_error do
        KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
          application_sources: {path => "import Foundation\n"}, kitchen_kit_sources: {}
        )
      end
    end
    assert_contract_error do
      KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
        application_sources: {}, kitchen_kit_sources: {"KitchenKit/Domain/Recipe.swift" => "import Foundation\n"}
      )
    end
  end

  def test_rejects_storage_frameworks_in_domain_and_package_only_libraries
    %w[Interface/Domain Modules/Domain Libraries/KitchenEvidence/Interface].each do |home|
      error = assert_contract_error do
        KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
          application_sources: {},
          kitchen_kit_sources: {"KitchenKit/#{home}/Store.swift" => "internal import class CoreData.NSManagedObject"}
        )
      end
      assert_includes error.message, "storage frameworks"
    end
  end

  def test_rejects_presentation_implementation_in_kitchen_kit
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
        application_sources: {
          "KitchenMemory/KitchenMemoryApp.swift" => "import SwiftUI\n"
        },
        kitchen_kit_sources: {
          "KitchenKit/Modules/Logic/AccidentalView.swift" => "import SwiftUI\n"
        }
      )
    end

    assert_includes error.message, "presentation implementation must remain outside KitchenKit"
    assert_includes error.message, "KitchenKit/Modules/Logic/AccidentalView.swift"
  end

  def test_rejects_scoped_and_attributed_presentation_imports_in_kitchen_kit
    [
      "import struct SwiftUI.Color\n",
      "@preconcurrency import UIKit\n"
    ].each do |contents|
      assert_contract_error do
        KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
          application_sources: {},
          kitchen_kit_sources: {"KitchenKit/Modules/Logic/AccidentalView.swift" => contents}
        )
      end
    end
  end

  def test_allows_presentation_import_words_in_comments_and_multiline_strings
    contents = <<~'SWIFT'
      /*
      import SwiftUI
      */
      let example = """
      import UIKit
      """
    SWIFT

    KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
      application_sources: {},
      kitchen_kit_sources: {"KitchenKit/Modules/Logic/ImportExample.swift" => contents}
    )
  end

  def test_rejects_new_kitchen_kit_responsibility_home
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_application_source_taxonomy(
        application_sources: {},
        kitchen_kit_sources: {
          "KitchenKit/Presentation/RecipeFormatter.swift" => "import Foundation\n"
        }
      )
    end

    assert_includes error.message, "KitchenKit Swift source must remain in an accepted responsibility"
    assert_includes error.message, "KitchenKit/Presentation/RecipeFormatter.swift"
  end

  def test_rejects_obsolete_target_metadata
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_obsolete_project_metadata(
        'remoteInfo = "KitchenMemory iOS";'
      )
    end

    assert_includes error.message, "obsolete Xcode target metadata"
    assert_includes error.message, "KitchenMemory iOS"
  end

  def test_rejects_non_product_schema_tool_in_xcode_project
    %w[CloudKitSchema CloudKitProductionSchemaAdmin SessionCloudKitAcceptance CookingSessionPrototype PrimaryScreenPrototype].each do |tool|
      fixture = Fixture.new
      fixture.project << "path = Tools/#{tool};\n"

      error = assert_contract_error { validate(fixture) }

      assert_includes error.message, "non-product tool must remain outside the Xcode project"
      assert_includes error.message, tool
    end
  end

  def test_allows_synchronized_navigator_group_without_target_membership
    fixture = Fixture.new
    fixture.project << <<~GROUP
		FFFFFFFFFFFFFFFFFFFFFFFF /* docs */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = docs;
		};
    GROUP

    result = validate(fixture)

    assert_equal 3, result[:target_count]
  end

  def test_rejects_missing_or_unexpected_native_target
    fixture = Fixture.new
    fixture.project.sub!('name = "KitchenMemoryTests";', 'name = "OrphanedKit";')

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "native targets"
    assert_includes error.message, "missing: KitchenMemoryTests"
    assert_includes error.message, "unexpected: OrphanedKit"
  end

  def test_rejects_wrong_target_product_type
    fixture = Fixture.new
    fixture.project.sub!(
      'productType = "com.apple.product-type.bundle.unit-test";',
      'productType = "com.apple.product-type.application";'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "product type"
  end

  def test_rejects_incomplete_application_configuration_matrix
    configurations = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS - ["Develop"]
    fixture = Fixture.new("KitchenMemory" => configurations)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory configurations"
    assert_includes error.message, "missing: Develop"
  end

  def test_rejects_incomplete_hosted_configuration_matrix
    configurations = KitchenMemory::ProjectStructure::APP_CONFIGURATIONS - ["ProductionTesting"]
    fixture = Fixture.new("KitchenMemoryTests" => configurations)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryTests configurations"
    assert_includes error.message, "missing: ProductionTesting"
  end

  def test_rejects_project_configuration_using_wrong_xcconfig
    fixture = Fixture.new
    fixture.project.sub!(
      "path = Develop.xcconfig;",
      "path = Production.xcconfig;"
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "project Develop must use Develop.xcconfig"
  end

  def anchored_configuration_fixture(folder: "Configurations", filename: "Develop.xcconfig")
    fixture = Fixture.new
    anchor = "FFFFFFFFFFFFFFFFFFFFFFFF"
    fixture.project << <<~GROUP
		#{anchor} /* Configurations */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = #{folder};
			sourceTree = "<group>";
		};
    GROUP
    fixture.project.sub!(/baseConfigurationReference = [0-9A-F]+ \/\* Develop\.xcconfig \*\/;/,
      "baseConfigurationReferenceAnchor = #{anchor} /* Configurations */;\n" \
      "\t\t\tbaseConfigurationReferenceRelativePath = #{filename};")
    fixture
  end

  def test_accepts_configuration_in_synchronized_folder
    assert_equal 3, validate(anchored_configuration_fixture).fetch(:target_count)
  end

  def test_rejects_anchored_configuration_in_wrong_folder
    assert_contract_error { validate(anchored_configuration_fixture(folder: "Other")) }
  end

  def test_rejects_anchored_configuration_using_wrong_file
    error = assert_contract_error { validate(anchored_configuration_fixture(filename: "Production.xcconfig")) }
    assert_includes error.message, "project Develop must use Develop.xcconfig"
  end

  def test_rejects_anchored_configuration_with_missing_anchor
    fixture = anchored_configuration_fixture
    fixture.project.sub!("baseConfigurationReferenceAnchor = FFFFFFFFFFFFFFFFFFFFFFFF",
      "baseConfigurationReferenceAnchor = EEEEEEEEEEEEEEEEEEEEEEEE")
    assert_contract_error { validate(fixture) }
  end

  def test_rejects_project_configuration_with_automatic_merged_binaries
    fixture = Fixture.new
    fixture.project.sub!("MERGED_BINARY_TYPE = none;", "MERGED_BINARY_TYPE = automatic;")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "project Debug must set MERGED_BINARY_TYPE to none"
  end

  def test_host_and_tests_must_link_the_locked_remote_package
    contract = KitchenMemory::ProjectStructure
    project = File.read(File.expand_path("../../KitchenMemory.xcodeproj/project.pbxproj", __dir__))
    revision = KitchenMemory::KitchenKitPackage.revision
    contract.validate_package_linkage(project, revision)
    assert_contract_error do
      contract.validate_package_linkage(project.sub("upToNextMinorVersion", "upToNextMajorVersion"), revision)
    end
    assert_contract_error do
      contract.validate_package_linkage(project.sub("minimumVersion = 1.1.0;", "minimumVersion = 1.0.0;"), revision)
    end
    without_links = project.gsub("KitchenKit in Frameworks */ = {isa = PBXBuildFile; productRef",
                                 "KitchenKit in Frameworks */ = {isa = PBXBuildFile; fileRef")
    error = assert_contract_error { contract.validate_package_linkage(without_links, revision) }
    assert_includes error.message, "declare and link one product"
    assert_contract_error { contract.validate_package_linkage(project, "0" * 40) }
    assert_contract_error { contract.validate_package_linkage(project.sub("kind = revision;", "kind = branch;"), revision) }
    assert_contract_error { contract.validate_package_linkage(project.sub("ctwelve/KitchenKit.git", "other/KitchenKit.git"), revision) }
  end

  def test_rejects_duplicate_kitchenkit_link_in_hosted_tests
    fixture = Fixture.new
    target_id = fixture.target_ids.fetch("KitchenMemoryTests")
    start = fixture.project.index("#{target_id} /* KitchenMemoryTests */ = {")
    phase_list = fixture.project.index("buildPhases = (", start)
    fixture.project.insert(phase_list + "buildPhases = (".length, "\n\t\t\t\tFFFFFFFFFFFFFFFFFFFFFFF1,")
    fixture.project << <<~OBJECTS
      FFFFFFFFFFFFFFFFFFFFFFF1 /* Frameworks */ = {
        isa = PBXFrameworksBuildPhase;
        files = (
          FFFFFFFFFFFFFFFFFFFFFFF2,
        );
      };
      FFFFFFFFFFFFFFFFFFFFFFF2 /* KitchenKit in Frameworks */ = {isa = PBXBuildFile; fileRef = FFFFFFFFFFFFFFFFFFFFFFF3 /* KitchenKit.framework */; };
      FFFFFFFFFFFFFFFFFFFFFFF3 /* KitchenKit.framework */ = {isa = PBXFileReference; path = KitchenKit.framework; };
    OBJECTS
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "must link the same dynamic package as its host"
  end

  def test_rejects_hardened_runtime_in_cloud_test_host
    fixture = Fixture.new
    fixture.project.sub!("ENABLE_HARDENED_RUNTIME = NO;", "ENABLE_HARDENED_RUNTIME = YES;")
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "ProductionTesting must set ENABLE_HARDENED_RUNTIME to NO"
  end

  def test_rejects_disabling_hardened_runtime_outside_cloud_test_host
    fixture = Fixture.new
    start = fixture.project.index('/* Production configuration for PBXNativeTarget "KitchenMemory" */ =')
    setting = fixture.project.index("ENABLE_HARDENED_RUNTIME = YES;", start)
    fixture.project[setting, "ENABLE_HARDENED_RUNTIME = YES;".length] = "ENABLE_HARDENED_RUNTIME = NO;"
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "Production must set ENABLE_HARDENED_RUNTIME to YES"
  end

  def test_rejects_project_deployment_target_drift
    fixture = Fixture.new
    fixture.project.sub!("MACOSX_DEPLOYMENT_TARGET = 27.0;", "MACOSX_DEPLOYMENT_TARGET = 26.0;")
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "must set MACOSX_DEPLOYMENT_TARGET to 27.0"
  end

  def test_rejects_target_deployment_override
    fixture = Fixture.new
    fixture.project.sub!("SUPPORTED_PLATFORMS =", "IPHONEOS_DEPLOYMENT_TARGET = 26.0;\n\t\t\t\tSUPPORTED_PLATFORMS =")
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "must inherit or set IPHONEOS_DEPLOYMENT_TARGET to 27.0"
  end

  def test_rejects_localization_contract_phase_after_product_build_phase
    fixture = Fixture.new
    target_name = "KitchenMemoryTests"
    prebuild = "#{fixture.prebuild_phase_ids.fetch(target_name)} " \
      "/* Embed Localization Catalog Contract */"
    sources = "#{fixture.source_phase_ids.fetch(target_name)} /* Sources */"
    fixture.project.sub!("#{prebuild},\n#{sources},", "#{sources},\n#{prebuild},")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryTests must run"
    assert_includes error.message, "before every product build phase"
  end

  def test_rejects_wrong_platform_info_plist
    fixture = Fixture.new
    fixture.project.sub!(
      '"INFOPLIST_FILE[sdk=macosx*]" = KitchenMemory/Resources/Info-macOS.plist;',
      '"INFOPLIST_FILE[sdk=macosx*]" = KitchenMemory/Resources/Info-iOS.plist;'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory Debug must generate common bundle metadata"
  end

  def test_rejects_base_bundle_name_that_does_not_match_product_filename
    fixture = Fixture.new
    fixture.project.sub!(
      "INFOPLIST_KEY_CFBundleDisplayName = KitchenMemory;",
      'INFOPLIST_KEY_CFBundleDisplayName = "Kitchen Memory";'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "generate common bundle metadata"
  end

  def test_rejects_disabled_info_plist_generation
    fixture = Fixture.new
    fixture.project.sub!("GENERATE_INFOPLIST_FILE = YES;", "GENERATE_INFOPLIST_FILE = NO;")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory Debug must generate common bundle metadata"
  end

  def test_rejects_missing_ios_info_plist_selection
    fixture = Fixture.new
    fixture.project.sub!(
      "\t\t\t\t\"INFOPLIST_FILE[sdk=iphoneos*]\" = KitchenMemory/Resources/Info-iOS.plist;\n",
      ""
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory Debug must generate common bundle metadata"
  end

  def test_rejects_source_entitlements_in_testing_configuration
    fixture = Fixture.new
    fixture.project.sub!(
      "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = net.ctwelve.KitchenMemory;\n\t\t\t};\n\t\t\tname = Testing;",
      "\t\t\t\t\"CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]\" = " \
        "\"KitchenMemory/Resources/KitchenMemory-iOS.entitlements\";\n" \
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = net.ctwelve.KitchenMemory;\n" \
        "\t\t\t};\n\t\t\tname = Testing;"
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory Testing must select only"
  end

  def test_rejects_missing_project_owned_macos_sandbox_capability
    fixture = Fixture.new
    fixture.project.sub!("\t\t\t\t\"ENABLE_APP_SANDBOX[sdk=macosx*]\" = YES;\n", "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "must express macOS sandbox capabilities in build settings"
  end

  def test_rejects_missing_user_selected_file_read_capability
    fixture = Fixture.new
    fixture.project.sub!("\t\t\t\t\"ENABLE_USER_SELECTED_FILES[sdk=macosx*]\" = readwrite;\n", "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "must express macOS sandbox capabilities in build settings"
  end

  def test_rejects_develop_configuration_using_production_bundle_identifier
    fixture = Fixture.new
    fixture.project.sub!(
      "PRODUCT_BUNDLE_IDENTIFIER = net.ctwelve.dev.KitchenMemory;",
      "PRODUCT_BUNDLE_IDENTIFIER = net.ctwelve.KitchenMemory;"
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "Develop must use bundle identifier net.ctwelve.dev.KitchenMemory"
  end

  def test_rejects_target_missing_synchronized_source_group
    fixture = Fixture.new
    fixture.project.sub!(/^\s*[0-9A-F]+ \/\* KitchenMemory \*\/,[\t ]*\n/, "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory synchronized groups"
    assert_includes error.message, "missing: KitchenMemory"
  end

  def test_rejects_platform_group_without_info_plist_exception
    fixture = Fixture.new
    fixture.project.sub!(/^\s*[0-9A-F]+ \/\* Info.plist exception for KitchenMemory \*\/,[\t ]*\n/, "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory must contain exactly one Info.plist membership exception"
  end

  def test_accepts_the_unified_source_info_plist_membership_exception
    fixture = Fixture.new

    result = validate(fixture)

    assert_equal 3, result[:target_count]
  end

  def test_rejects_missing_ios_only_launch_resource_filters
    fixture = Fixture.new
    fixture.project.sub!(/^[\t ]*platformFiltersByRelativePath = \{.*?^[\t ]*\};\n/m, "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "iOS-only launch resource filters"
  end

  def test_accepts_separate_editable_platform_info_plists
    ios_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-iOS.plist", __dir__))
    macos_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-macOS.plist", __dir__))

    KitchenMemory::ProjectStructure.validate_info_plist_sources(
      ios_contents: ios_contents,
      macos_contents: macos_contents
    )
  end

  def test_rejects_empty_camera_purpose
    resources = File.expand_path("../../KitchenMemory/Resources", __dir__)
    ios = File.read(File.join(resources, "Info-iOS.plist")).sub(
      /(<key>NSCameraUsageDescription<\/key>\s*<string>)[^<]+/, '\1 '
    )
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_info_plist_sources(
        ios_contents: ios, macos_contents: File.read(File.join(resources, "Info-macOS.plist"))
      )
    end
    assert_includes error.message, "camera purpose"
  end

  def test_rejects_ios_only_key_in_macos_info_plist
    ios_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-iOS.plist", __dir__))
    macos_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-macOS.plist", __dir__)).sub(
      "</dict>",
      "\t<key>UILaunchStoryboardName</key>\n\t<string>LaunchScreen</string>\n</dict>"
    )

    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_info_plist_sources(
        ios_contents: ios_contents,
        macos_contents: macos_contents
      )
    end

    assert_includes error.message, "source macOS Info.plist keys"
    assert_includes error.message, "unexpected: UILaunchStoryboardName"
  end

  def test_rejects_ios_info_plist_without_remote_notification_mode
    ios_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-iOS.plist", __dir__)).sub(
      "\t\t<string>remote-notification</string>\n",
      ""
    )
    macos_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-macOS.plist", __dir__))

    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_info_plist_sources(
        ios_contents: ios_contents,
        macos_contents: macos_contents
      )
    end

    assert_includes error.message, "UIBackgroundModes must contain remote-notification and fetch"
  end

  def test_rejects_mismatched_background_maintenance_identifier
    ios_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-iOS.plist", __dir__)).sub(
      "net.ctwelve.KitchenMemory.maintenance", "net.ctwelve.KitchenMemory.wrong-task"
    )
    macos_contents = File.read(File.expand_path("../../KitchenMemory/Resources/Info-macOS.plist", __dir__))
    error = assert_contract_error do
      KitchenMemory::ProjectStructure.validate_info_plist_sources(
        ios_contents: ios_contents,
        macos_contents: macos_contents
      )
    end
    assert_includes error.message, "must register the records maintenance task"
  end

  def test_rejects_non_native_application_platform
    fixture = Fixture.new
    fixture.project.sub!(
      'SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";',
      'SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "must support only iphoneos, iphonesimulator, macosx"
  end

  def test_rejects_missing_ios_compatibility_exclusion
    fixture = Fixture.new
    fixture.project.sub!("\t\t\t\tSUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD = NO;\n", "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD"
  end

  def test_rejects_incomplete_sdk_conditional_ui_test_host_map
    fixture = Fixture.new
    fixture.project.sub!(
      '"TEST_TARGET_NAME[sdk=macosx*]" = "KitchenMemory";',
      '"TEST_TARGET_NAME[sdk=macosx*]" = "ObsoleteMacApp";'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "map every native SDK to KitchenMemory"
  end

  def test_rejects_missing_unified_hosted_test_settings
    fixture = Fixture.new
    fixture.project.sub!("\t\t\t\tBUNDLE_LOADER = \"$(TEST_HOST)\";\n", "")

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryTests Debug must be hosted by KitchenMemory"
  end

  def test_rejects_substitution_of_native_target_for_package_tests
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenKit.xctestplan"))
    plan["testTargets"].first["target"]["containerPath"] = "container:KitchenMemory.xcodeproj"
    fixture.plans["KitchenKit.xctestplan"] = JSON.generate(plan)
    error = assert_contract_error { validate(fixture) }
    assert_includes error.message, "unhosted KitchenKit package tests"
  end

  def test_rejects_unexpected_shared_scheme
    fixture = Fixture.new
    fixture.schemes["Obsolete.xcscheme"] = "<Scheme/>"

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "shared schemes"
    assert_includes error.message, "unexpected: Obsolete"
  end

  def test_only_development_ui_tests_may_be_disabled
    [
      ["KitchenMemory.xctestplan", "KitchenMemoryUITests", false],
      ["KitchenMemory.xctestplan", "KitchenMemoryTests", true],
      ["KitchenMemoryCloud.xctestplan", "KitchenMemoryUITests", true]
    ].each do |filename, name, expected|
      fixture = Fixture.new
      plan = JSON.parse(fixture.plans.fetch(filename))
      entry = plan.fetch("testTargets").find { |target| target.dig("target", "name") == name }
      expected ? entry["enabled"] = false : entry.delete("enabled")
      fixture.plans[filename] = JSON.generate(plan)

      error = assert_contract_error { validate(fixture) }

      assert_includes error.message, "#{filename} target #{name} must remain #{expected ? 'enabled' : 'disabled'}"
    end
  end

  def test_rejects_platform_plan_without_ui_smoke_target
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenMemory.xctestplan"))
    plan["testTargets"].reject! do |entry|
      entry.dig("target", "name") == "KitchenMemoryUITests"
    end
    fixture.plans["KitchenMemory.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory.xctestplan test targets"
    assert_includes error.message, "missing: KitchenMemoryUITests"
  end

  def test_rejects_parallel_ui_smoke_target
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenMemory.xctestplan"))
    ui_target = plan.fetch("testTargets").find do |entry|
      entry.dig("target", "name") == "KitchenMemoryUITests"
    end
    ui_target["parallelizable"] = true
    fixture.plans["KitchenMemory.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryUITests must remain serial"
  end

  def test_rejects_parallel_hosted_application_test_target
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenMemory.xctestplan"))
    hosted_target = plan.fetch("testTargets").find do |entry|
      entry.dig("target", "name") == "KitchenMemoryTests"
    end
    hosted_target["parallelizable"] = true
    fixture.plans["KitchenMemory.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryTests must remain serial"
  end

  def test_rejects_platform_plan_with_wrong_variable_expansion_target
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenMemory.xctestplan"))
    plan["defaultOptions"]["targetForVariableExpansion"]["name"] = "KitchenKit"
    fixture.plans["KitchenMemory.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "expand variables against KitchenMemory"
  end

  def test_rejects_framework_scheme_without_debug_package_build
    fixture = Fixture.new
    fixture.schemes["KitchenKitCoverage.xcscheme"] = fixture.schemes.fetch("KitchenKitCoverage.xcscheme").sub(
      'TestAction buildConfiguration="Debug"', 'TestAction buildConfiguration="Testing"'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenKitCoverage TestAction must use Debug"
  end

  def test_rejects_framework_plan_using_application_variable_expansion
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenKit.xctestplan"))
    plan["defaultOptions"]["targetForVariableExpansion"] = {
      "containerPath" => "container:KitchenMemory.xcodeproj",
      "identifier" => fixture.target_ids.fetch("KitchenMemory"),
      "name" => "KitchenMemory"
    }
    fixture.plans["KitchenKit.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "expand variables against KitchenKitTests"
  end

  def test_requires_exact_framework_resource_bundle_override
    overrides = [nil, [], [{"key" => "PACKAGE_RESOURCE_BUNDLE_PATH", "value" => "/tmp"}],
                 [{"key" => "PACKAGE_RESOURCE_BUNDLE_PATH", "value" => "$(BUILT_PRODUCTS_DIR)", "enabled" => false}],
                 [{"key" => "PACKAGE_RESOURCE_BUNDLE_PATH", "value" => "$(BUILT_PRODUCTS_DIR)"},
                  {"key" => "OTHER_OVERRIDE", "value" => "unexpected"}]]
    overrides.each do |override|
      fixture = Fixture.new
      plan = JSON.parse(fixture.plans.fetch("KitchenKit.xctestplan"))
      plan["defaultOptions"]["environmentVariableEntries"] = override
      fixture.plans["KitchenKit.xctestplan"] = JSON.generate(plan)

      error = assert_contract_error { validate(fixture) }

      assert_includes error.message, "package resource-bundle override"
    end
  end

  def test_rejects_resource_bundle_override_in_application_plan
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenMemory.xctestplan"))
    plan["defaultOptions"]["environmentVariableEntries"] = [
      {"key" => "PACKAGE_RESOURCE_BUNDLE_PATH", "value" => "$(BUILT_PRODUCTS_DIR)"}
    ]
    fixture.plans["KitchenMemory.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory.xctestplan must retain Xcode's default diagnostics"
  end

  def test_rejects_platform_scheme_using_debug_for_tests
    fixture = Fixture.new
    fixture.schemes["KitchenMemory.xcscheme"] = fixture.schemes.fetch(
      "KitchenMemory.xcscheme"
    ).sub('TestAction buildConfiguration="Testing"', 'TestAction buildConfiguration="Debug"')

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemory TestAction must use Testing"
  end

  def test_cloud_keeps_optimized_package_tests_outside_the_host_plan
    fixture = Fixture.new
    package = JSON.parse(fixture.plans.fetch("KitchenKit.xctestplan"))
    cloud = JSON.parse(fixture.plans.fetch("KitchenMemoryCloud.xctestplan"))
    cloud["testTargets"].concat(package.fetch("testTargets"))
    fixture.plans["KitchenMemoryCloud.xctestplan"] = JSON.generate(cloud)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenMemoryCloud.xctestplan test targets"
    assert_includes error.message, "KitchenKitTests"
  end

  def test_rejects_cloud_plan_as_local_default
    fixture = Fixture.new
    fixture.schemes["KitchenMemory.xcscheme"] = fixture.schemes.fetch("KitchenMemory.xcscheme").sub(
      'reference="container:KitchenMemory.xctestplan" default="YES"',
      'reference="container:KitchenMemory.xctestplan"'
    )
    fixture.schemes["KitchenMemory.xcscheme"] = fixture.schemes.fetch("KitchenMemory.xcscheme").sub(
      'reference="container:KitchenMemoryCloud.xctestplan"',
      'reference="container:KitchenMemoryCloud.xctestplan" default="YES"'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "only default test plan"
  end

  def test_rejects_kitchenkit_plan_without_framework_test_target
    fixture = Fixture.new
    plan = JSON.parse(fixture.plans.fetch("KitchenKit.xctestplan"))
    plan["testTargets"] = []
    fixture.plans["KitchenKit.xctestplan"] = JSON.generate(plan)

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenKit.xctestplan test targets"
    assert_includes error.message, "missing: KitchenKitTests"
  end

  def test_rejects_redundant_scheme_testable_when_plan_owns_membership
    fixture = Fixture.new
    fixture.schemes["KitchenKitCoverage.xcscheme"] = fixture.schemes.fetch("KitchenKitCoverage.xcscheme").sub(
      "</TestPlans>",
      <<~XML.chomp
        </TestPlans>
        <Testables>
          <TestableReference skipped="NO">
            <BuildableReference
              BlueprintIdentifier="#{fixture.target_ids.fetch('KitchenKitTests')}"
              BlueprintName="KitchenKitTests"
              ReferencedContainer="container:../../.build/SourcePackages/checkouts/KitchenKit"/>
          </TestableReference>
        </Testables>
      XML
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "leave test-target membership exclusively to KitchenKit.xctestplan"
  end

  def test_rejects_automatic_plan_creation_alongside_explicit_plan
    fixture = Fixture.new
    fixture.schemes["KitchenKitCoverage.xcscheme"] = fixture.schemes.fetch("KitchenKitCoverage.xcscheme").sub(
      '<TestAction buildConfiguration="Debug">',
      '<TestAction buildConfiguration="Debug" shouldAutocreateTestPlan="YES">'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "must not combine an explicit plan with automatic-plan creation"
  end

  def test_rejects_kitchenkit_profile_using_missing_release_configuration
    fixture = Fixture.new
    fixture.schemes["KitchenKitCoverage.xcscheme"] = fixture.schemes.fetch("KitchenKitCoverage.xcscheme").sub(
      '<ProfileAction buildConfiguration="Production">',
      '<ProfileAction buildConfiguration="Release">'
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "KitchenKitCoverage ProfileAction must use Production"
  end

  def test_rejects_runnable_product_in_kitchenkit_launch_action
    fixture = Fixture.new
    runnable = <<~RUNNABLE.chomp
      <BuildableProductRunnable>
        <BuildableReference
          BlueprintIdentifier="#{fixture.target_ids.fetch('KitchenKit')}"
          BlueprintName="KitchenKit"
          ReferencedContainer="container:../../.build/SourcePackages/checkouts/KitchenKit"/>
      </BuildableProductRunnable>
    RUNNABLE
    fixture.schemes["KitchenKitCoverage.xcscheme"] = fixture.schemes.fetch("KitchenKitCoverage.xcscheme").sub(
      '<LaunchAction buildConfiguration="Debug">',
      %(<LaunchAction buildConfiguration="Debug">#{runnable})
    )

    error = assert_contract_error { validate(fixture) }

    assert_includes error.message, "must not declare a runnable product"
  end

  private

  def validate(fixture)
    KitchenMemory::ProjectStructure.validate(
      project_contents: fixture.project,
      schemes: fixture.schemes,
      plans: fixture.plans
    )
  end

  def assert_contract_error(&block)
    assert_raises(KitchenMemory::ProjectStructure::ContractError, &block)
  end
end
