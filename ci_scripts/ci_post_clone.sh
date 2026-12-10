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

# Custom Xcode configurations build package modules without test access.
# Run the complete optimized package suite separately before the host action.
swift test --package-path "$repository_path/KitchenKit" -c release --force-resolved-versions

# Disable fingerprint validation for pinned package dependencies. This tradeoff
# enables SwiftLint in Xcode Cloud's noninteractive build environment.
defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation -bool YES

# Xcode's package-validation preference key deliberately contains this typo.
defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidatation -bool YES
