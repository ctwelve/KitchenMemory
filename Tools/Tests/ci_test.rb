#!/usr/bin/env ruby
# frozen_string_literal: true
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

require 'minitest/autorun'
require 'tmpdir'
require 'yaml'
require_relative '../ci'

class CITest < Minitest::Test
  def commands(lane, identity: nil)
    KitchenMemory::CI.commands(lane, '/tmp/evidence', destination: 'platform=macOS', identity: identity)
  end

  def test_mac_tests_fail_without_dedicated_signing
    assert_raises(RuntimeError) { commands('mac-tests') }
    build = commands('mac-tests', identity: 'TEST-IDENTITY').first.last
    assert_includes build, 'CODE_SIGN_IDENTITY=TEST-IDENTITY'
    refute_includes build, 'CODE_SIGNING_ALLOWED=NO'
    assert_equal 'KitchenMemory', build[build.index('-testPlan') + 1]
  end

  def test_core_has_exact_coverage_and_consumer_checks_after_tests
    jobs = commands('core')
    assert_equal %w[test coverage companion interface], jobs.map(&:first)
    assert_includes jobs.first.last, 'test'
    refute_includes jobs.first.last, 'test-without-building'
    result = jobs.first.last[jobs.first.last.index('-resultBundlePath') + 1]
    assert_includes jobs.first.last, '-enableCodeCoverage'
    assert_equal 'YES', jobs.first.last[jobs.first.last.index('-enableCodeCoverage') + 1]
    assert_equal result, jobs[1].last.last
  end

  def test_cloud_runs_optimized_package_tests_for_each_platform_and_never_for_archive
    script = File.expand_path('../../ci_scripts/ci_post_clone.sh', __dir__)
    # Exercise the real branch selection without contacting Git, Xcode or user preferences.
    stubs = <<~'SH'
      git() { :; }
      defaults() { :; }
      mktemp() { echo /tmp/evidence; }
      ruby() { :; }
      sh() { echo "$*"; return "$XCODE_RESULT"; }
      . "$0"
    SH
    run = lambda do |platform, action, result|
      env = {'CI_PRODUCT_PLATFORM' => platform, 'CI_XCODEBUILD_ACTION' => action, 'XCODE_RESULT' => result.to_s}
      Open3.capture3(env, 'sh', '-c', stubs, script)
    end
    %w[macOS iOS].each do |platform|
      output, error, status = run.call(platform, 'build-for-testing', 0)
      assert status.success?, error
      assert_equal "Tools/run-optimized-package-tests.sh #{platform} /tmp/evidence", output.strip
      refute run.call(platform, 'build-for-testing', 1).last.success?
      assert_empty run.call(platform, 'archive', 0).first
    end
    assert_equal 2, run.call(nil, 'build-for-testing', 0).first.lines.size
  end

  def test_daily_build_checks_production_without_archiving
    assert_equal %w[production export], commands('mac-build').map(&:first)
    jobs = commands('ios-build')
    assert_equal %w[production], jobs.map(&:first)
    assert_includes jobs.last.last, 'Production'
    refute_includes jobs.flatten, 'archive'
  end

  def workflow(name)
    YAML.load_file(File.expand_path("../../.github/workflows/#{name}.yml", __dir__))
  end

  def test_only_package_consumers_receive_the_read_only_deploy_key
    jobs = workflow('development').fetch('jobs')
    assert_equal 'ubuntu-latest', jobs.fetch('repository').fetch('runs-on')
    jobs.each do |name, job|
      steps = job.fetch('steps')
      checkout = steps.find { |step| step.fetch('uses', '').start_with?('actions/checkout@') }
      assert_equal({'persist-credentials' => false}, checkout.fetch('with'))
      package = steps.select { |step| step['uses'] == './.github/actions/checkout-kitchenkit' }
      if %w[repository build core-tests ios-tests analysis mac-tests].include?(name)
        assert_equal 1, package.size, name
        assert_equal 1, steps.index(package.first), name
        assert_equal({'deploy-key' => '${{ secrets.KITCHENKIT_DEPLOY_KEY }}'}, package.first.fetch('with'))
      else
        assert_empty package, name
        refute_includes job.to_s, 'KITCHENKIT_DEPLOY_KEY'
      end
    end
  end

  def test_checkout_uses_the_swiftpm_lock_and_limits_ssh_to_the_private_repository
    action = YAML.load_file(File.expand_path('../../.github/actions/checkout-kitchenkit/action.yml', __dir__))
    pin, fetch = action.fetch('runs').fetch('steps')
    assert_includes pin.fetch('run'), 'ruby Tools/kitchenkit-package.rb --revision'
    assert_match(/\Aactions\/checkout@[0-9a-f]{40}\z/, fetch.fetch('uses'))
    assert_equal({
      'repository' => 'ctwelve/KitchenKit', 'path' => KitchenMemory::KitchenKitPackage::PATH, 'fetch-depth' => 0,
      'ref' => '${{ steps.pin.outputs.revision }}', 'ssh-key' => '${{ inputs.deploy-key }}',
      'persist-credentials' => false
    }, fetch.fetch('with'))
  end

  def test_app_resolves_the_private_remote_through_the_verified_checkout_only
    command = commands('mac-build').first.last
    assert_includes command, '-project'
    assert_equal 'system', command[command.index('-scmProvider') + 1]
    assert_includes command, '-onlyUsePackageVersionsFromResolvedFile'
    env = KitchenMemory::CI.package_environment
    assert_equal 'https://github.com/ctwelve/KitchenKit.git', env.fetch('GIT_CONFIG_VALUE_0')
    assert_match %r{/.build/SourcePackages/checkouts/KitchenKit/\.git\.insteadOf$}, env.fetch('GIT_CONFIG_KEY_0')
    test = commands('core').first.last
    assert_includes test, '-workspace'
    assert_equal KitchenMemory::KitchenKitPackage::WORKSPACE, test[test.index('-workspace') + 1]
    refute_includes test, '-project'
  end

  def test_every_stack_base_and_merge_queue_receive_checks
    triggers = workflow('development').fetch('on') { workflow('development').fetch(true) }
    refute triggers.fetch('pull_request').key?('branches')
    assert_includes triggers.fetch('pull_request').fetch('types'), 'edited'
    assert triggers.key?('merge_group')
    assert_equal ['main'], triggers.fetch('push').fetch('branches')
  end

  def test_aggregate_rejects_skipped_failed_and_cancelled_jobs
    job = workflow('development').fetch('jobs').fetch('required')
    assert_equal 'always()', job.fetch('if')
    assert_equal %w[decision repository build core-tests ios-tests mac-tests analysis], job.fetch('needs')
    script = job.fetch('steps').first.fetch('run')
    good = {'DECISION_RESULT' => 'success', 'VALIDATION_MODE' => 'full', 'ANALYSIS_RESULT' => 'skipped', 'REPOSITORY_RESULT' => 'success', 'BUILD_RESULT' => 'success', 'CORE_TEST_RESULT' => 'success', 'IOS_TEST_RESULT' => 'success', 'MAC_TEST_RESULT' => 'success'}
    assert Open3.capture3(good, 'bash', '-c', script).last.success?
    %w[DECISION_RESULT REPOSITORY_RESULT BUILD_RESULT CORE_TEST_RESULT IOS_TEST_RESULT MAC_TEST_RESULT].product(%w[failure skipped cancelled]).each do |key, result|
      refute Open3.capture3(good.merge(key => result), 'bash', '-c', script).last.success?, "Accepted #{key}=#{result}"
    end
  end

  def test_reuse_requires_verified_source_and_skipped_native_lanes
    script = workflow('development').fetch('jobs').fetch('required').fetch('steps').first.fetch('run')
    env = {'DECISION_RESULT' => 'success', 'REPOSITORY_RESULT' => 'success',
           'VALIDATION_MODE' => 'reuse', 'SOURCE_RUN' => '42', 'ANALYSIS_RESULT' => 'skipped',
           'BUILD_RESULT' => 'skipped', 'CORE_TEST_RESULT' => 'skipped', 'IOS_TEST_RESULT' => 'skipped', 'MAC_TEST_RESULT' => 'skipped'}
    assert Open3.capture3(env, 'bash', '-c', script).last.success?
    refute Open3.capture3(env.merge('SOURCE_RUN' => ''), 'bash', '-c', script).last.success?
    %w[BUILD_RESULT CORE_TEST_RESULT IOS_TEST_RESULT MAC_TEST_RESULT].product(%w[success failure cancelled]).each do |key, result|
      refute Open3.capture3(env.merge(key => result), 'bash', '-c', script).last.success?, "Accepted #{key}=#{result} for reuse"
    end
    assert Open3.capture3(env.merge('VALIDATION_MODE' => 'fast'), 'bash', '-c', script).last.success?
    %w[BUILD_RESULT CORE_TEST_RESULT IOS_TEST_RESULT MAC_TEST_RESULT].each do |key|
      refute Open3.capture3(env.merge('VALIDATION_MODE' => 'fast', key => 'failure'), 'bash', '-c', script).last.success?
    end
  end

  def test_cloud_collection_starts_from_completion_without_a_wait_job
    jobs = workflow('release').fetch('jobs')
    refute jobs.key?('wait')
    refute jobs.fetch('collect').key?('needs')
    triggers = workflow('release').fetch('on') { workflow('release').fetch(true) }
    assert triggers.key?('status')
    assert triggers.key?('workflow_dispatch')
    refute triggers.key?('push')
    assert_includes jobs.fetch('collect').fetch('if'), "github.event.state == 'success'"
    assert_equal 30, jobs.fetch('collect').fetch('timeout-minutes')
  end

  def test_source_policy_preserves_governed_main_and_supports_merge_queue
    script = workflow('pr-source-policy').fetch('jobs').fetch('source-branch-policy').fetch('steps').first.fetch('run')
    assert Open3.capture3({'EVENT_NAME' => 'pull_request', 'HEAD_REF' => 'release-eng/test'}, 'bash', '-c', script).last.success?
    refute Open3.capture3({'EVENT_NAME' => 'pull_request', 'HEAD_REF' => 'unreviewed'}, 'bash', '-c', script).last.success?
    assert Open3.capture3({'EVENT_NAME' => 'merge_group', 'HEAD_REF' => ''}, 'bash', '-c', script).last.success?
  end

  def test_failed_command_stops_before_dependent_checks
    Dir.mktmpdir do |output|
      marker = File.join(output, 'should-not-exist')
      jobs = [['failure', [RbConfig.ruby, '-e', 'exit 7']],
              ['later', [RbConfig.ruby, '-e', 'File.write(ARGV.first, "bad")', marker]]]
      assert_raises(RuntimeError) { KitchenMemory::CI.run(jobs, output) }
      refute File.exist?(marker)
      assert File.file?(File.join(output, 'failure.log'))
    end
  end
end
