#!/usr/bin/ruby
# frozen_string_literal: true
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require "json"
require "open3"
require_relative "kitchenkit-package"

# xccov can attribute static Swift package targets to the test bundle or
# omit them altogether. Read the coverage map of the linked dynamic product.
def capture(*args)
  output, status = Open3.capture2("xcrun", *args)
  abort "Coverage gate error: #{args.first} failed" unless status.success?
  output
end

def check(condition, message)
  abort "Coverage gate error: #{message}" unless condition
end

check(ARGV.size == 1, "supply the Tests.xcresult path")
result = File.expand_path(ARGV.first)
root = File.expand_path("..", __dir__)
# Compare the compiler's KitchenKit-relative paths with the exact source checkout.
Dir.chdir(File.dirname(File.join(root, KitchenMemory::KitchenKitPackage::PATH)))
adapters = %w[
  KitchenKit/Interface/Persistence/Cloud/PersonalCloudStatusMonitor.swift
  KitchenKit/Interface/Persistence/Cloud/CloudKitAccountChecker.swift
  KitchenKit/Interface/Persistence/Cloud/CloudKitKitchenOwnerIDResolver.swift
  KitchenKit/Modules/Logic/PrivatePhotoJPEGEncoder.swift
]
adapters.each { |path| check(File.file?(path), "runtime-adapter exclusion is missing: #{path}") }
check(File.readable?(result), "unreadable result bundle")
metadata = JSON.parse(capture("xcresulttool", "get", "build-results", "--compact", "--path", result))
start = Float(metadata.fetch("startTime"))
inputs = Dir["KitchenKit/{Interface,Modules,Libraries,Resources,Tests}/**/*", "KitchenKit/Package.*",
             "KitchenKit/Resources/**/.xccurrentversion"]
inputs.concat(Dir.chdir(root) do
  Dir["Tools/PackageTests/**/*.xcscheme", "Tools/PackageTests/*.xctestplan",
      "Tools/PackageTests/*.xcworkspace/contents.xcworkspacedata", KitchenMemory::KitchenKitPackage::LOCK]
    .map { |path| File.join(root, path) }
end)
inputs.each do |path|
  check(File.mtime(path).to_f < start, "coverage input changed after build start: #{path}") if File.file?(path)
end
build = File.join(File.dirname(result), "DerivedData/Build")
products = File.join(build, "Products/Debug")
framework = File.join(products, "PackageFrameworks/KitchenKit.framework/KitchenKit")
profiles = Dir[File.join(build, "ProfileData/*/Coverage.profdata")]
check(profiles.size == 1 && File.file?(framework), "expected a single clean profile and its KitchenKit product")
profile = profiles.first
check([profile, framework].all? { |path| File.mtime(path).to_f >= start }, "stale instrumented product or profile")

commands = capture("xcresulttool", "get", "log", "--type", "build", "--path", result)
           .lines.grep(/"commandDetails"/)
sources = Dir["KitchenKit/{Interface,Modules,Libraries}/**/*.swift"]
check(!sources.empty?, "no package sources")
# A timestamp check alone cannot detect deleted inputs. Compare compiler evidence
# in both directions, including tests and declaration-only production files.
compiled = commands.flat_map { |line| line.scan(%r{KitchenKit/(?:Interface|Modules|Libraries|Tests)/[^ "]+?\.swift\b}) }.uniq
current = sources + Dir["KitchenKit/Tests/**/*.swift"]
changed = (compiled - current) + (current - compiled)
check(changed.empty?, "package membership changed: #{changed.sort.join(', ')}")
sources.each do |source|
  target = source[%r{^KitchenKit/Libraries/([^/]+)/}, 1] || "KitchenKit"
  marker = "(in target '#{target}' from project 'KitchenKit')"
  # Declaration-only sources have no LLVM regions. Require positive compiler evidence as well.
  check(commands.any? { |line| line.include?(marker) && line.include?("/#{source}") },
        "#{target} did not compile source #{source}")
end
report = JSON.parse(capture("llvm-cov", "export", framework, "-instr-profile", profile, "-summary-only"))
counts = {}
report.fetch("data").each do |entry|
  entry.fetch("files").each do |file|
    path = file.fetch("filename")[%r{KitchenKit/(?:Interface|Modules|Libraries)/.*\.swift$}]
    next unless path
    check(sources.include?(path) && !counts.key?(path), "unexpected source #{path}")
    lines = file.fetch("summary").fetch("lines")
    total, covered = lines.fetch("count"), lines.fetch("covered")
    check(total.is_a?(Integer) && covered.is_a?(Integer) && covered.between?(0, total), "invalid counts for #{path}")
    counts[path] = [covered, total]
  end
end
targets = sources.map { |s| s[%r{^KitchenKit/Libraries/([^/]+)/}, 1] || "KitchenKit" }.uniq
targets.each do |target|
  folder = target == "KitchenKit" ? %r{^KitchenKit/(Interface|Modules)/} : %r{^KitchenKit/Libraries/#{target}/}
  check(counts.any? { |path, (_, total)| path.match?(folder) && total.positive? }, "no executable lines for #{target}")
end
excluded = counts.select { |path, _| adapters.include?(path) }.values.sum(&:last)
included = counts.reject { |path, _| adapters.include?(path) }
covered = included.values.sum(&:first)
total = included.values.sum(&:last)
puts "KitchenKit: #{covered}/#{total} business-logic executable lines covered (#{excluded} runtime-adapter lines excluded)"
included.each { |path, (n, count)| warn "#{path}: #{n}/#{count}" unless n == count }
check(total.positive? && covered == total, "#{total - covered} uncovered business-logic line(s)")
