#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "minitest/autorun"
require_relative "../check-software-inventory"

class CheckSoftwareInventoryTest < Minitest::Test
  PROJECT = begin
    configurations = %w[Debug Develop Testing Production ProductionTesting]
    identifier = 0
    configurations.map do |configuration|
      identifier += 1
      <<~CONFIGURATION
		#{format('%024X', identifier)} /* #{configuration} configuration for PBXNativeTarget "KitchenMemory" */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CURRENT_PROJECT_VERSION = 1;
				MARKETING_VERSION = 0.1.1;
			};
			name = #{configuration};
		};
      CONFIGURATION
    end.join
  end

  RESOLVED = JSON.generate(
    "pins" => [
      {
        "identity" => "defaults",
        "location" => "https://github.com/sindresorhus/Defaults",
        "state" => {
          "revision" => "00a7465a0668a87fa159e779b9d80f1f9652357e",
          "version" => "9.0.9"
        }
      }
    ]
  )

  def sbom(
    version: "0.1.1",
    dependency_version: "9.0.9",
    revision: "00a7465a0668a87fa159e779b9d80f1f9652357e",
    document_version: version,
    namespace_version: document_version,
    package_url_version: version
  )
    JSON.generate(
      "spdxVersion" => "SPDX-2.3",
      "dataLicense" => "CC0-1.0",
      "name" => "Kitchen Memory #{document_version} source dependency inventory",
      "documentNamespace" => "https://example.test/sbom/#{namespace_version}/fixture",
      "packages" => [
        {
          "name" => "Kitchen Memory",
          "SPDXID" => "SPDXRef-Package-KitchenMemory",
          "versionInfo" => version,
          "licenseDeclared" => "MIT",
          "externalRefs" => [
            {
              "referenceCategory" => "PACKAGE-MANAGER",
              "referenceType" => "purl",
              "referenceLocator" => "pkg:github/ctwelve/kitchenmemory@#{package_url_version}"
            }
          ]
        },
        {
          "name" => "Defaults",
          "SPDXID" => "SPDXRef-Package-Defaults",
          "versionInfo" => dependency_version,
          "downloadLocation" => "https://github.com/sindresorhus/Defaults",
          "licenseDeclared" => "MIT",
          "externalRefs" => [
            {
              "referenceCategory" => "PACKAGE-MANAGER",
              "referenceType" => "purl",
              "referenceLocator" => "pkg:github/sindresorhus/defaults@#{dependency_version}"
            },
            {
              "referenceCategory" => "PERSISTENT-ID",
              "referenceType" => "gitoid",
              "referenceLocator" => "gitoid:commit:sha1:#{revision}"
            },
            {
              "referenceCategory" => "OTHER",
              "referenceType" => "resolved-package-identity",
              "referenceLocator" => "defaults"
            }
          ]
        }
      ]
    )
  end

  def validate(contents = sbom, resolved: RESOLVED)
    KitchenMemory::SoftwareInventory.validate(
      resolved_contents: resolved,
      sbom_contents: contents,
      project_contents: PROJECT
    )
  end

  def test_matching_inventory_passes
    result = validate

    assert_equal 2, result[:package_count]
    assert_equal 1, result[:resolved_package_count]
    assert_equal "0.1.1", result[:marketing_version]
  end

  def test_rejects_stale_application_version
    error = assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(
        version: "0.1.0",
        document_version: "0.1.1",
        package_url_version: "0.1.1"
      ))
    end

    assert_includes error.message, "SBOM version"
  end

  def test_rejects_stale_document_version
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(document_version: "0.1.0"))
    end
  end

  def test_rejects_stale_document_namespace
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(namespace_version: "0.1.0"))
    end
  end

  def test_rejects_stale_application_package_url
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(package_url_version: "0.1.0"))
    end
  end

  def test_rejects_stale_dependency_version
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(dependency_version: "9.0.8"))
    end
  end

  def test_rejects_stale_revision
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom(revision: "1111111111111111111111111111111111111111"))
    end
  end

  def test_rejects_stale_dependency_url_and_commit_disguised_as_an_archive_checksum
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom.sub("defaults@9.0.9", "defaults@9.0.8"))
    end
    inventory = JSON.parse(sbom)
    package = inventory["packages"].last
    package["externalRefs"].reject! { |ref| ref["referenceType"] == "gitoid" }
    revision = JSON.parse(RESOLVED).dig("pins", 0, "state", "revision")
    package["checksums"] = [{ "algorithm" => "SHA1", "checksumValue" => revision }]
    assert_raises(KitchenMemory::SoftwareInventory::ContractError) { validate(JSON.generate(inventory)) }
  end

  def test_undokit_requires_the_reviewed_release_line_notice_and_both_consumers
    contract = KitchenMemory::SoftwareInventory
    package = {
      "SPDXID" => "SPDXRef-Package-UndoKit", "versionInfo" => "1.1.0", "licenseDeclared" => "MIT",
      "externalRefs" => [{ "referenceCategory" => "OTHER", "referenceType" => "resolved-package-identity",
                           "referenceLocator" => "undokit" }]
    }
    edges = %w[KitchenMemory KitchenKit].map do |name|
      { "spdxElementId" => "SPDXRef-Package-#{name}", "relationshipType" => "DEPENDS_ON",
        "relatedSpdxElement" => package["SPDXID"] }
    end
    inventory = { "packages" => [package], "relationships" => edges }
    check = lambda do |version|
      contract.validate_undokit(inventory: inventory, notices: "===== UndoKit #{version} (MIT) =====\n")
    end
    check.call("1.1.0")
    package["versionInfo"] = "1.1.1"
    check.call("1.1.1")
    assert_raises(contract::ContractError) { check.call("0.2.1") }
    %w[1.0.2 1.2.0 1.1.1-beta].each do |version|
      package["versionInfo"] = version
      assert_raises(contract::ContractError) { check.call(version) }
    end
    package["versionInfo"] = "1.1.0"
    edges.pop
    assert_raises(contract::ContractError) { check.call("1.1.0") }
  end

  def test_rejects_missing_resolved_package
    resolved = JSON.generate(
      "pins" => JSON.parse(RESOLVED).fetch("pins") + [
        {
          "identity" => "another-package",
          "location" => "https://example.invalid/another-package",
          "state" => {
            "revision" => "2222222222222222222222222222222222222222",
            "version" => "1.0.0"
          }
        }
      ]
    )

    error = assert_raises(KitchenMemory::SoftwareInventory::ContractError) do
      validate(sbom, resolved: resolved)
    end

    assert_includes error.message, "missing: another-package"
  end

  def test_package_pin_must_match_checkout_inventory_and_app_dependencies
    revision = "a" * 40
    pins = JSON.parse(RESOLVED).fetch("pins")
    pin = {
      "identity" => "kitchenkit", "location" => KitchenMemory::KitchenKitPackage::URL,
      "kind" => "remoteSourceControl", "state" => {"revision" => revision}
    }
    package = {
      "SPDXID" => "SPDXRef-Package-KitchenKit", "versionInfo" => revision,
      "downloadLocation" => pin["location"], "licenseDeclared" => "MIT",
      "externalRefs" => [
        { "referenceCategory" => "OTHER", "referenceType" => "resolved-package-identity",
          "referenceLocator" => "kitchenkit" },
        { "referenceCategory" => "PACKAGE-MANAGER", "referenceType" => "purl",
          "referenceLocator" => "pkg:github/ctwelve/kitchenkit@#{revision}" },
        { "referenceCategory" => "PERSISTENT-ID", "referenceType" => "gitoid",
          "referenceLocator" => "gitoid:commit:sha1:#{revision}" }
      ]
    }
    inventory = JSON.parse(sbom)
    inventory["packages"] << package
    resolved = JSON.generate("pins" => pins + [pin])
    validate(JSON.generate(inventory), resolved: resolved)
    inputs = {checkout: revision, inventory: inventory, package_pins: pins, app_pins: pins + [pin]}
    contract = KitchenMemory::SoftwareInventory
    contract.validate_kitchenkit(**inputs)
    {checkout: "b" * 40, inventory: {"packages" => []}, app_pins: [pin]}.each do |key, value|
      assert_raises(contract::ContractError) { contract.validate_kitchenkit(**inputs.merge(key => value)) }
    end
    package["versionInfo"] = "b" * 40
    assert_raises(contract::ContractError) { validate(JSON.generate(inventory), resolved: resolved) }
    [[], [pin, pin], [pin.merge("location" => "https://example.invalid/KitchenKit.git")],
     [pin.merge("state" => {"branch" => "main", "revision" => revision})],
     [pin.merge("state" => {"revision" => "abc123"})]].each do |invalid|
      assert_raises(RuntimeError) { KitchenMemory::KitchenKitPackage.revision(invalid) }
    end
  end
end
