#!/bin/sh
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

set -eu
cd "$(dirname "$0")/.."
ruby Tools/kitchenkit-package.rb --resolve
build=${2:?Supply disposable DerivedData for the unhosted tests}
case "$1" in
  macOS)
    destination='platform=macOS'
    products="$build/Build/Products/ProductionTesting"
    resources=/Resources
    ;;
  iOS)
    destination=$(ruby -r ./Tools/ci.rb -e 'puts KitchenMemory::CI.simulator_destination')
    products="$build/Build/Products/ProductionTesting-iphonesimulator"
    resources=''
    ;;
  *) echo 'Expected macOS or iOS' >&2; exit 2 ;;
esac

package_action() {
  xcodebuild "$1" -workspace Tools/PackageTests/KitchenKitCoverage.xcworkspace -scheme KitchenKitCoverage \
    -testPlan KitchenKit -configuration ProductionTesting -destination "$destination" \
    -derivedDataPath "$build" -onlyUsePackageVersionsFromResolvedFile \
    -skipPackagePluginValidation -skipMacroValidation -parallel-testing-enabled NO \
    ENABLE_TESTABILITY=YES CODE_SIGNING_ALLOWED=NO
}

package_action build-for-testing
# SwiftPM's optimized Bundle.module ignores PACKAGE_RESOURCE_BUNDLE_PATH.
# The unhosted runner has no embedding app. Give its two dynamic frameworks
# their own compiled resources, only inside this unsigned testing product.
for bundle in KitchenKit_KitchenKit.bundle UndoKit_UndoKitPersistence.bundle; do
  module=${bundle%%_*}
  folder="$products/PackageFrameworks/$module.framework$resources"
  test -d "$folder"
  ditto "$products/$bundle" "$folder/$bundle"
done
package_action test-without-building
