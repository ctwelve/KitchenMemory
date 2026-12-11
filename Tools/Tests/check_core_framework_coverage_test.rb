#!/usr/bin/env ruby
# frozen_string_literal: true
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "open3"
require "json"

class CoreFrameworkCoverageTest < Minitest::Test
  # Exercise the shell gate with controlled Xcode reports, not native execution.
  # Every source must still appear in the expected target's build log.
  def with_report(covered: 10, missing_adapter: false, omit_library: false, wrong_target: false, deleted_test: false)
    Dir.mktmpdir("coverage-contract") do |root|
      paths = %w[
        KitchenKit/Interface/Persistence/Cloud/PersonalCloudStatusMonitor.swift
        KitchenKit/Interface/Persistence/Cloud/CloudKitAccountChecker.swift
        KitchenKit/Interface/Persistence/Cloud/CloudKitKitchenOwnerIDResolver.swift
        KitchenKit/Modules/Logic/PrivatePhotoJPEGEncoder.swift
        KitchenKit/Modules/Domain/Business.swift
        KitchenKit/Libraries/KitchenEvidence/Interface/Graph.swift
        KitchenKit/Tests/Test.swift
        Configurations/Testing.xcconfig
        KitchenMemory.xcodeproj/project.pbxproj
        Tools/PackageTests/KitchenKitCoverage.xcworkspace/xcshareddata/xcschemes/KitchenKitCoverage.xcscheme
        KitchenMemory.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
      ]
      paths.map! { |path| path.start_with?("KitchenKit/") ? ".build/SourcePackages/checkouts/#{path}" : path }
      paths.each do |relative|
        path = File.join(root, relative)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "fixture")
        File.utime(Time.at(1), Time.at(1), path)
      end
      FileUtils.mkdir_p(File.join(root, "Tools"))
      FileUtils.cp(File.expand_path("../check-core-framework-coverage.sh", __dir__), File.join(root, "Tools"))
      FileUtils.cp(File.expand_path("../check-package-coverage.rb", __dir__), File.join(root, "Tools"))
      FileUtils.cp(File.expand_path("../kitchenkit-package.rb", __dir__), File.join(root, "Tools"))
      %w[ProfileData/Mac/Coverage.profdata Products/Debug/PackageFrameworks/KitchenKit.framework/KitchenKit].each do |file|
        path = File.join(root, "DerivedData/Build", file)
        FileUtils.mkdir_p(File.dirname(path))
        FileUtils.touch(path)
      end
      sources = paths.first(6)
      report = sources.each_with_index.map do |path, index|
        count = index == 4 ? covered : (index == 5 ? 10 : 0)
        {filename: "/runner/repository/#{path}", summary: {lines: {count: 10, covered: count}}}
      end
      report.pop if omit_library
      File.write(File.join(root, "report"), JSON.generate({data: [{files: report}]}))
      File.write(File.join(root, "build"), JSON.generate({
        commandDetails: paths.first(7).map do |path|
          target = !wrong_target && path.include?("/Libraries/") ? "KitchenEvidence" : "KitchenKit"
          "/runner/repository/#{path} (in target '#{target}' from project 'KitchenKit')"
        end.join(" ")
      }))
      File.write(File.join(root, "xcrun"), <<~SH)
        #!/bin/sh
        case "$1 $2 $3" in
          'xcresulttool get build-results') echo '{"startTime":2}' ;;
          'xcresulttool get log') cat '#{root}/build' ;;
          'llvm-cov export '*) cat '#{root}/report' ;;
          *) exit 99 ;;
        esac
      SH
      File.chmod(0o755, File.join(root, "xcrun"))
      FileUtils.mkdir_p(File.join(root, "Tests.xcresult"))
      File.unlink(File.join(root, sources[1])) if missing_adapter
      File.unlink(File.join(root, paths[6])) if deleted_test
      yield Open3.capture3({"PATH" => "#{root}:#{ENV.fetch('PATH')}"}, "sh",
                          File.join(root, "Tools/check-core-framework-coverage.sh"), File.join(root, "Tests.xcresult"))
    end
  end

  def test_moved_and_split_runtime_adapters_preserve_the_existing_exclusion
    with_report do |out, err, status|
      assert status.success?, err
      assert_includes out, "20/20 business-logic executable lines covered (40 runtime-adapter lines excluded)"
    end
  end

  def test_private_target_requires_both_compilation_and_measured_lines
    with_report(omit_library: true) do |_out, err, status|
      refute status.success?
      assert_includes err, "no executable lines for KitchenEvidence"
    end
    with_report(wrong_target: true) do |_out, err, status|
      refute status.success?
      assert_includes err, "KitchenEvidence did not compile"
    end
  end

  def test_deleting_a_test_invalidates_existing_coverage
    with_report(deleted_test: true) do |_out, err, status|
      refute status.success?
      assert_includes err, "package membership changed"
      assert_includes err, "KitchenKit/Tests/Test.swift"
    end
  end

  def test_one_uncovered_business_line_still_fails
    with_report(covered: 9) do |_out, err, status|
      refute status.success?
      assert_includes err, "1 uncovered business-logic line(s)"
    end
  end

  def test_stale_exclusion_path_fails_explicitly
    with_report(missing_adapter: true) do |_out, err, status|
      refute status.success?
      assert_includes err, "runtime-adapter exclusion is missing"
      assert_includes err, "CloudKitAccountChecker.swift"
    end
  end
end
