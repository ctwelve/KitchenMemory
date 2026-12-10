#!/bin/bash

set -euo pipefail

tool_directory="$(cd "$(dirname "$0")" && pwd)"
repository_root="$(cd "$tool_directory/../.." && pwd)"
build_root="${KM_ACCEPTANCE_BUILD_ROOT:-/private/tmp/KitchenMemorySessionAcceptanceBuild}"
derived_data="$build_root/DerivedData"
app="$build_root/SessionCloudKitAcceptance.app"
products="$derived_data/Build/Products/Develop"
numerics_shims="$derived_data/SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include"
framework="$products/KitchenKit.framework"
product_app="$products/KitchenMemory.app"
executable="$app/Contents/MacOS/SessionCloudKitAcceptance"

xcodebuild build \
  -quiet \
  -project "$repository_root/KitchenMemory.xcodeproj" \
  -scheme KitchenMemory \
  -configuration Develop \
  -destination 'platform=macOS' \
  -derivedDataPath "$derived_data"

if [[ ! -d "$framework" || ! -f "$product_app/Contents/embedded.provisionprofile" ]]; then
  echo "The signed Kitchen Memory Develop products were not produced." >&2
  exit 1
fi

mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
cp "$tool_directory/Info.plist" "$app/Contents/Info.plist"
cp "$product_app/Contents/embedded.provisionprofile" \
  "$app/Contents/embedded.provisionprofile"
ditto "$products/PackageFrameworks/UndoKit.framework" "$app/Contents/Frameworks/UndoKit.framework"
ditto "$framework" "$app/Contents/Frameworks/KitchenKit.framework"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun swiftc \
  -swift-version 6 \
  -parse-as-library \
  -enable-testing \
  -target arm64-apple-macos27.0 \
  -sdk "$sdk" \
  -I "$products" \
  -Xcc "-fmodule-map-file=$numerics_shims/module.modulemap" \
  -Xcc "-I$numerics_shims" \
  -F "$products" \
  -framework KitchenKit \
  -framework CoreData \
  -F "$products/PackageFrameworks" \
  -Xlinker -rpath \
  -Xlinker '@executable_path/../Frameworks' \
  "$tool_directory"/Sources/*.swift \
  "$tool_directory/../CloudKitSchema/SchemaInspection.swift" \
  -o "$executable"

identity="${KM_ACCEPTANCE_SIGNING_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity="$(security find-identity -v -p codesigning | awk -F '"' '/Apple Development/ { print $2; exit }')"
fi
if [[ -z "$identity" ]]; then
  echo "Set KM_ACCEPTANCE_SIGNING_IDENTITY to an Apple Development identity." >&2
  exit 1
fi

codesign --force --sign "$identity" --timestamp=none \
  "$app/Contents/Frameworks/UndoKit.framework" "$app/Contents/Frameworks/KitchenKit.framework"
codesign --force --sign "$identity" --timestamp=none \
  --entitlements "$tool_directory/SessionCloudKitAcceptance.entitlements" \
  "$app"
codesign --verify --deep --strict "$app"

echo "$app"
