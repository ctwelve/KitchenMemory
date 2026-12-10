#!/bin/bash
set -euo pipefail

directory="$(cd "$(dirname "$0")" && pwd)"
products="${1:?Supply the candidate macOS Develop products directory}"
admin="${KM_PRODUCTION_SCHEMA_BUILD_ROOT:-/private/tmp/KitchenMemoryProductionSchemaAdminBuild}/CloudKitProductionSchemaAdmin.app"
acceptance="${KM_ACCEPTANCE_BUILD_ROOT:-/private/tmp/KitchenMemorySessionAcceptanceBuild}/SessionCloudKitAcceptance.app"
for app in "$admin" "$acceptance"; do
  codesign --verify --deep --strict "$app"
done
temporary="$(mktemp -d /private/tmp/KitchenMemorySessionAcceptance-XXXXXXXX)"
trap 'rm -rf "$temporary"' EXIT
"$admin/Contents/MacOS/CloudKitProductionSchemaAdmin" schema > "$temporary/admin.json"
KM_ACCEPTANCE_DISPOSABLE_ROOT="$temporary" \
  "$acceptance/Contents/MacOS/SessionCloudKitAcceptance" schema > "$temporary/acceptance.json"

shims="${KM_NUMERICS_SHIMS:-$products/../../../SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include}"
xcrun swiftc -swift-version 6 -parse-as-library -target arm64-apple-macos27.0 \
  -I "$products" -F "$products/PackageFrameworks" -framework KitchenKit \
  -Xcc "-fmodule-map-file=$shims/module.modulemap" -Xcc "-I$shims" \
  -Xlinker -rpath -Xlinker "$products" -Xlinker -rpath -Xlinker "$products/PackageFrameworks" \
  "$directory/CheckModel.swift" "$directory/SchemaInspection.swift" -o "$temporary/check"
# The optimized bundle accessor looks beside a standalone executable.
ditto "$products/KitchenKit_KitchenKit.bundle" "$temporary/KitchenKit_KitchenKit.bundle"
"$temporary/check" "$temporary/admin.json" "$temporary/acceptance.json"
