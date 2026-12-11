#!/usr/bin/env ruby
# frozen_string_literal: true
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require 'json'
require 'open3'

module KitchenMemory
  # Only source-level checks and the unhosted suite need a predictable checkout.
  # Ordinary app builds let Xcode manage their own SwiftPM directory.
  module KitchenKitPackage
    ROOT = File.expand_path('..', __dir__)
    URL = 'https://github.com/ctwelve/KitchenKit.git'
    LOCK = 'KitchenMemory.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
    PACKAGES = '.build/SourcePackages'
    PATH = "#{PACKAGES}/checkouts/KitchenKit"
    TESTS = 'Tools/PackageTests'
    WORKSPACE = "#{TESTS}/KitchenKitCoverage.xcworkspace"
    CONTAINER = "container:../../#{PATH}"

    module_function

    def revision(pins = JSON.parse(File.read(File.join(ROOT, LOCK))).fetch('pins'))
      matches = pins.select { |pin| pin['identity'] == 'kitchenkit' }
      pin = matches.first
      unless matches.one? && pin['kind'] == 'remoteSourceControl' && pin['location'] == URL &&
             pin.fetch('state').keys == ['revision'] && pin.dig('state', 'revision').to_s.match?(/\A[0-9a-f]{40}\z/)
        raise 'Expected one exact KitchenKit revision from the private Swift package in Package.resolved'
      end
      pin['state']['revision']
    end

    def checkout
      directory = File.join(ROOT, PATH)
      return unless File.exist?(File.join(directory, '.git'))

      changes, status = Open3.capture2('git', '-C', directory, 'status', '--porcelain', '--untracked-files=all')
      raise "Unexpected changes in #{PATH}. Preserve them before resolving packages." unless status.success? && changes.empty?

      head, status = Open3.capture2('git', '-C', directory, 'rev-parse', 'HEAD')
      raise "Cannot identify #{PATH}" unless status.success?
      head.strip
    end

    def resolve
      expected = revision
      return if checkout == expected

      success = system('xcodebuild', '-resolvePackageDependencies', '-project', 'KitchenMemory.xcodeproj',
                       '-scheme', 'KitchenMemory', '-onlyUsePackageVersionsFromResolvedFile',
                       '-clonedSourcePackagesDirPath', File.join(ROOT, PACKAGES), chdir: ROOT)
      raise "Failed to resolve KitchenKit at #{expected}" unless success && checkout == expected
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV
  when ['--revision'] then puts KitchenMemory::KitchenKitPackage.revision
  when ['--resolve'] then KitchenMemory::KitchenKitPackage.resolve
  else abort 'Usage: ruby Tools/kitchenkit-package.rb --revision | --resolve'
  end
end
