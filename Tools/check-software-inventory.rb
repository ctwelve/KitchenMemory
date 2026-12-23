#!/usr/bin/ruby
# frozen_string_literal: true

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "json"
require_relative "kitchenkit-package"
require_relative "check-release-version"

module KitchenMemory
  module SoftwareInventory
    RESOLVED_IDENTITY_REFERENCE = "resolved-package-identity"
    APP_PACKAGE_ID = "SPDXRef-Package-KitchenMemory"
    APP_PACKAGE_URL_PREFIX = "pkg:github/ctwelve/kitchenmemory@"

    class ContractError < StandardError; end

    module_function

    def validate(resolved_contents:, sbom_contents:, project_contents:)
      resolved = JSON.parse(resolved_contents)
      sbom = JSON.parse(sbom_contents)
      assert_equal("SPDX version", sbom["spdxVersion"], "SPDX-2.3")
      assert_equal("SBOM data license", sbom["dataLicense"], "CC0-1.0")

      packages = sbom.fetch("packages")
      packages_by_id = packages.to_h { |package| [package.fetch("SPDXID"), package] }
      unless packages_by_id.length == packages.length
        raise ContractError, "SBOM package SPDX identifiers must be unique"
      end

      marketing_version, = ReleaseVersion.source_values(project_contents)
      assert_equal(
        "SBOM document name",
        sbom["name"],
        "Kitchen Memory #{marketing_version} source dependency inventory"
      )
      namespace_segment = "/sbom/#{marketing_version}/"
      unless sbom.fetch("documentNamespace", "").include?(namespace_segment)
        raise ContractError,
              "SBOM document namespace must contain #{namespace_segment.inspect}"
      end

      app = packages_by_id.fetch(APP_PACKAGE_ID)
      assert_equal("Kitchen Memory SBOM version", app["versionInfo"], marketing_version)
      assert_equal("Kitchen Memory declared license", app["licenseDeclared"], "MIT")
      app_package_url = reference(app, "PACKAGE-MANAGER", "purl")
      assert_equal(
        "Kitchen Memory package URL",
        app_package_url,
        "#{APP_PACKAGE_URL_PREFIX}#{marketing_version}"
      )

      resolved_packages = packages.each_with_object([]) do |package, result|
        identity = resolved_identity(package)
        result << [identity, package] if identity
      end
      inventory_by_identity = resolved_packages.to_h
      if inventory_by_identity.length != resolved_packages.length
        raise ContractError, "resolved package identities must be unique in the SBOM"
      end

      pins = resolved.fetch("pins")
      pins_by_identity = pins.to_h { |pin| [pin.fetch("identity"), pin] }
      raise ContractError, "duplicate package in Package.resolved" unless pins_by_identity.size == pins.size
      assert_exact_set(
        "resolved package identities",
        inventory_by_identity.keys,
        pins_by_identity.keys
      )

      pins_by_identity.each do |identity, pin|
        package = inventory_by_identity.fetch(identity)
        state = pin.fetch("state")
        version = identity == "kitchenkit" ? KitchenKitPackage.revision(pins) : state.fetch("version")
        assert_equal("#{identity} version", package["versionInfo"], version)
        assert_equal("#{identity} source", package["downloadLocation"], pin.fetch("location"))
        repo = pin.fetch("location").delete_prefix("https://github.com/").delete_suffix(".git").downcase
        assert_equal("#{identity} package URL", reference(package, "PACKAGE-MANAGER", "purl"), "pkg:github/#{repo}@#{version}")
        assert_equal("#{identity} revision", reference(package, "PERSISTENT-ID", "gitoid"),
                     "gitoid:commit:sha1:#{state.fetch('revision')}")
        if [nil, "", "NOASSERTION"].include?(package["licenseDeclared"])
          raise ContractError, "#{identity} must record a reviewed declared license"
        end
      end

      {
        package_count: packages.length,
        resolved_package_count: pins.length,
        marketing_version: marketing_version
      }
    rescue JSON::ParserError, KeyError => error
      raise ContractError, error.message
    end

    def validate_kitchenkit(checkout:, inventory:, package_pins:, app_pins:)
      revision = KitchenKitPackage.revision(app_pins)
      assert_equal("KitchenKit checkout", checkout, revision)
      package = inventory.fetch("packages").find { |item| resolved_identity(item) == "kitchenkit" }
      raise ContractError, "missing KitchenKit package in the SBOM" unless package

      assert_equal("KitchenKit license", package["licenseDeclared"], "MIT")
      assert_equal("KitchenKit dependency pins outside the app graph", package_pins - app_pins, [])
    end

    def validate_undokit(inventory:, notices:)
      package = inventory.fetch("packages").find { |item| resolved_identity(item) == "undokit" }
      raise ContractError, "missing UndoKit package" unless package

      version = package["versionInfo"]
      raise ContractError, "expected a stable UndoKit 1.1.x release" unless version.to_s.match?(/\A1\.1\.(0|[1-9]\d*)\z/)

      assert_equal("UndoKit license", package["licenseDeclared"], "MIT")
      assert_equal("UndoKit distribution notice", notices.lines.grep(/^===== UndoKit /).map(&:strip),
                   ["===== UndoKit #{version} (MIT) ====="])
      consumers = inventory.fetch("relationships").select do |edge|
        edge["relationshipType"] == "DEPENDS_ON" && edge["relatedSpdxElement"] == package["SPDXID"]
      end
      assert_exact_set("UndoKit consumers", consumers.map { |edge| edge["spdxElementId"] },
                       [APP_PACKAGE_ID, "SPDXRef-Package-KitchenKit"])
    end

    def reference(package, category, type)
      refs = package.fetch("externalRefs", []).select { |entry| entry["referenceType"] == type }
      return if refs.empty?
      unless refs.one? && refs.first["referenceCategory"] == category
        raise ContractError, "#{package['name']} must have one #{category} #{type} reference"
      end
      refs.first.fetch("referenceLocator")
    end

    def resolved_identity(package)
      reference(package, "OTHER", RESOLVED_IDENTITY_REFERENCE)
    end

    def assert_equal(label, actual, expected)
      return if actual == expected

      raise ContractError, "#{label} must be #{expected.inspect}; found #{actual.inspect}"
    end

    def assert_exact_set(label, actual, expected)
      return if actual.sort == expected.sort

      missing = expected - actual
      unexpected = actual - expected
      details = []
      details << "missing: #{missing.join(', ')}" unless missing.empty?
      details << "unexpected: #{unexpected.join(', ')}" unless unexpected.empty?
      raise ContractError, "#{label} differ (#{details.join('; ')})"
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  root = File.expand_path("..", __dir__)
  resolved_path = File.join(root, KitchenMemory::KitchenKitPackage::LOCK)

  begin
    sbom_contents = File.read(File.join(root, "SBOM.spdx.json"))
    inventory = JSON.parse(sbom_contents)
    result = KitchenMemory::SoftwareInventory.validate(
      resolved_contents: File.read(resolved_path),
      sbom_contents: sbom_contents,
      project_contents: File.read(File.join(root, "KitchenMemory.xcodeproj", "project.pbxproj"))
    )
    KitchenMemory::SoftwareInventory.validate_kitchenkit(
      checkout: KitchenMemory::KitchenKitPackage.checkout,
      inventory: inventory,
      package_pins: JSON.parse(File.read(File.join(root, KitchenMemory::KitchenKitPackage::PATH, "Package.resolved"))).fetch("pins"),
      app_pins: JSON.parse(File.read(resolved_path)).fetch("pins")
    )
    KitchenMemory::SoftwareInventory.validate_undokit(
      inventory: inventory,
      notices: File.read(File.join(root, "KitchenMemory/Resources/ThirdPartyNotices.txt"))
    )
    puts "Validated Kitchen Memory #{result[:marketing_version]} software inventory: " \
         "#{result[:package_count]} components, " \
         "#{result[:resolved_package_count]} resolved packages."
  rescue KitchenMemory::SoftwareInventory::ContractError, JSON::ParserError, KeyError, Errno::ENOENT => error
    warn "Software inventory contract failed: #{error.message}"
    exit 1
  end
end
