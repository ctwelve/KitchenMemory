#!/bin/bash

set -euo pipefail

tool_directory="$(cd "$(dirname "$0")" && pwd)"
repository_root="$(cd "$tool_directory/../.." && pwd)"
build_root="${KM_ACCEPTANCE_BUILD_ROOT:-/private/tmp/KitchenMemorySessionAcceptanceBuild}"
derived_data="$build_root/DerivedData"
app="$build_root/SessionCloudKitAcceptance.app"
products="$derived_data/Build/Products/Develop"
numerics_shims="$derived_data/SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include"
framework="$products/PackageFrameworks/KitchenKit.framework"
product_app="$products/KitchenMemory.app"
executable="$app/Contents/MacOS/SessionCloudKitAcceptance"

xcodebuild build \
  -quiet \
  -project "$repository_root/KitchenMemory.xcodeproj" \
  -scheme KitchenMemory \
  -configuration Develop \
  -destination 'platform=macOS' \
  -derivedDataPath "$derived_data" ENABLE_TESTABILITY=YES

if [[ ! -d "$framework" || ! -f "$product_app/Contents/embedded.provisionprofile" ]]; then
  echo "The signed Kitchen Memory Develop products were not produced." >&2
  exit 1
fi

mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
cp "$tool_directory/Info.plist" "$app/Contents/Info.plist"
cp "$product_app/Contents/embedded.provisionprofile" \
  "$app/Contents/embedded.provisionprofile"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun swiftc \
  -swift-version 6 \
  -parse-as-library \
  -enable-testing -D DEVELOP \
  -target arm64-apple-macos27.0 \
  -sdk "$sdk" \
  -I "$products" \
  -Xcc "-fmodule-map-file=$numerics_shims/module.modulemap" \
  -Xcc "-I$numerics_shims" \
  -F "$products/PackageFrameworks" \
  -framework KitchenKit \
  -framework CoreData \
  -Xlinker -rpath \
  -Xlinker '@executable_path/../Frameworks' \
  "$repository_root/KitchenMemory/Modules/Composition/CloudKitDevelopmentSchemaInitializer.swift" \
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

bash "$tool_directory/../CloudKitSchema/embed-package.sh" "$products" "$app/Contents/Frameworks" "$app/Contents/Resources" "$identity"
codesign --force --sign "$identity" --timestamp=none \
  --entitlements "$tool_directory/SessionCloudKitAcceptance.entitlements" \
  "$app"
codesign --verify --deep --strict "$app"

echo "$app"
