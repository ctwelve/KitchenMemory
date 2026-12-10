#!/bin/sh

# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

set -eu

repository_path=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)

# The linked package and its tests are pinned by the parent commit.
git -C "$repository_path" submodule update --init -- KitchenKit

# Share the same repository contracts with local checks and GitHub Actions.
ruby "$repository_path/Tools/check-repository.rb"

# The host plan cannot enable test access in an optimized package dependency.
# Limit the override to this standalone test build and keep its products out of archives.
if [ "${CI_XCODEBUILD_ACTION:-}" != archive ]; then
  cd "$repository_path"
  package_build=$(mktemp -d)
  # When no single platform is specified, require both suites.
  if [ "${CI_PRODUCT_PLATFORM:-}" != iOS ]; then
    sh Tools/run-optimized-package-tests.sh macOS "$package_build"
  fi
  if [ "${CI_PRODUCT_PLATFORM:-}" != macOS ]; then
    sh Tools/run-optimized-package-tests.sh iOS "$package_build"
  fi
fi

# Disable fingerprint validation for pinned package dependencies. This tradeoff
# enables SwiftLint in Xcode Cloud's noninteractive build environment.
defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation -bool YES

# Xcode's package-validation preference key deliberately contains this typo.
defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidatation -bool YES
