#!/bin/bash
# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

# All three standalone tools use the same package products as their matching app.
# SwiftPM can promote Collections to a shared dynamic framework with a derived name.
set -euo pipefail
products=$1
frameworks=$2
resources=$3
identity=$4
mkdir -p "$frameworks" "$resources"
shopt -s nullglob
for source in "$products"/PackageFrameworks/{KitchenKit,UndoKit,Collections_*_PackageProduct}.framework; do
  destination="$frameworks/$(basename "$source")"
  ditto "$source" "$destination"
  codesign --force --sign "$identity" --timestamp=none "$destination"
done
for name in KitchenKit UndoKit; do
  test -d "$frameworks/$name.framework"
  bundle="${name}_${name}.bundle"
  ditto "$products/$bundle" "$resources/$bundle"
done
