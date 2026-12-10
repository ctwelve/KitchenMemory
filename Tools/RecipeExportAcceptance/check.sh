#!/bin/bash
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

set -euo pipefail
products="${1:?Supply macOS build products}"
root=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
shims="${KM_NUMERICS_SHIMS:-$products/../../../SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include}"
frameworks="$products/KitchenMemory.app/Contents/Frameworks"
xcrun swiftc -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macos27.0" \
  -I "$products" -F "$frameworks" -framework KitchenKit \
  -Xcc "-fmodule-map-file=$shims/module.modulemap" -Xcc "-I$shims" \
  -Xlinker -rpath -Xlinker "$frameworks" \
  "$root/KitchenMemory/Modules/RecipeLibrary/RecipeArchive.swift" \
  "$root/Tools/RecipeExportAcceptance/Probe.swift" -o "$scratch/export"
# A single synthetic pixel. The export must carry a readable JPEG, with no source paths.
echo iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII= | base64 --decode > "$scratch/pixel.png"
"$scratch/export" "$scratch/pixel.png" "$scratch/Recipe.zip" > "$scratch/ids"
unzip -t "$scratch/Recipe.zip"
python3 "$root/Tools/RecipeExportAcceptance/verify.py" "$scratch"
