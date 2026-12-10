# Recipe library read experiment

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

## 2026-12-10

[Issue #335](https://github.com/ctwelve/KitchenMemory/issues/335) compares the
[published library read](https://github.com/ctwelve/KitchenMemory/blob/cb249f00a010e560f357adf67b9b683140fff560/KitchenKit/Interface/Logic/RecipeLibrary.swift)
with a read that classifies each Recipe once. The prerequisite integration
snapshot `9e8e37eb` has the same library read, authority reader and store model. The
trial keeps the existing authority projector and its store-wide checks for
identity collisions, ownership and ancestry. Each synchronous Core Data load
holds the classifications in a local dictionary and discards it on return.
Sample presence is derived from the loaded visible Recipes. Failure to read
the bundled sample catalog remains independent of the durable results.
Other repository adapters continue to use the individual reads.

## Specimen and method

The probe made one local SQLite store using KitchenKit's compiled model,
320 Recipes and 444 Recipe Revisions. Each Revision has ten ingredient lines,
six steps and one equipment entry. The store has 44 private media payloads
of 1 MiB and additional bundled media references. Revised Recipes have two
or three accepted Revisions. Twenty Recipes are deleted and twenty have
competing Selections. Each load returned 280 visible Recipes, 20
reconciliations, 20 Deleted Items and zero Recovery items. A separate test
fixture exercises the incomplete and corrupt cases.

The same binary and the same store were used for both modes on an Apple
silicon Mac (`Mac15,6`, 18 GiB, macOS 27.2.1, Xcode 27.2 build 27B52).
KitchenKit was built using the `Production` configuration with Swift
optimization enabled and compiler coverage disabled. The baseline mode runs
the four original repository reads and sample lookup in the original order.
The trial mode calls `RecipeLibrary.load()`. Each measured load uses a new
process and read context after an alternating warm-up pair. No store reseed
occurs between runs. The OS filesystem cache is warm.

Swift's monotonic clock measures the load after the store is opened. Peak
memory is whole-process maximum resident size (`getrusage`) through the end
of that load. Both figures come from runs with SQL logging off. A separate
pair with Core Data SQL logging counts the completed fetches between the
load markers. The number of those fetches matched the number of SQLite
`SELECT` statements in each interval.

## Reproduce

The [standalone probe](../../Tools/RecipeLibraryMeasurements/LoadProbe.swift)
uses only synthetic content in a new temporary store. Build from this checkout
on macOS. Seed once and wait for the command to finish before measuring.

```sh
probe="$(mktemp -d /private/tmp/KMRecipeLibrary.XXXXXX)"
build="$probe/build"
xcodebuild build -project KitchenMemory.xcodeproj -scheme KitchenKit \
  -configuration Production -destination 'platform=macOS' \
  -derivedDataPath "$build" ENABLE_CODE_COVERAGE=NO \
  CLANG_COVERAGE_MAPPING=NO CODE_SIGNING_ALLOWED=NO
products="$build/Build/Products/Production"
xcrun swiftc -parse-as-library -O -module-cache-path "$probe/modules" \
  -I "$products" -I "$build/Build/Intermediates.noindex/GeneratedModuleMaps" \
  -I "$build/SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include" \
  -F "$products" -F "$products/PackageFrameworks" \
  -Xlinker -rpath -Xlinker "$products" \
  -Xlinker -rpath -Xlinker "$products/PackageFrameworks" \
  Tools/RecipeLibraryMeasurements/LoadProbe.swift -o "$probe/load-probe"
"$probe/load-probe" seed "$probe/library.sqlite"

"$probe/load-probe" baseline "$probe/library.sqlite"
"$probe/load-probe" trial "$probe/library.sqlite"
for batch in 1 2 3 4 5 6 7; do
  if [ "$((batch % 2))" -eq 1 ]; then
    set -- baseline trial
  else
    set -- trial baseline
  fi
  for mode in "$@"; do
    "$probe/load-probe" "$mode" "$probe/library.sqlite"
  done
done > "$probe/samples.txt"
for mode in baseline trial; do
  "$probe/load-probe" "$mode" "$probe/library.sqlite" \
    -com.apple.CoreData.SQLDebug 1 > "$probe/$mode.sql" 2>&1
  awk '/^BEGIN LOAD/{in_load=1} /^END LOAD/{in_load=0}
       in_load && /total fetch execution time:/{fetches++}
       in_load && /sql: SELECT/{selects++}
       END{print fetches, selects}' "$probe/$mode.sql"
done
```

Each measurement row prints the mode, elapsed seconds, peak resident bytes
and the four section counts in visible, reconciliation, Deleted Items and
Recovery order.

## Behavior

`RecipeLibraryAuthorityReadTests` compares entire results against the
independent reads in a separate context, including nested Revision values,
Recovery reasons and the order of each section. The cases cover Save,
deletion and restoration across sibling writes, competing Selections,
incomplete delivery, late child-only data after Pruning, duplicate Selection
identities, foreign ancestry, and absent legacy projections. A failing sample
provider leaves durable content readable. Existing Core Data authority tests
also exercise duplicate Save and Revision identities, foreign ownership and
the missing-current-Revision error. [ADR 0017](../adr/0017-use-additive-recipe-authority-evidence.md)
defines the distinction between unavailable evidence and invalid authority.

## Results and decision

| Metric | Baseline | Trial | Reduction |
| --- | ---: | ---: | ---: |
| Completed Core Data fetches per load | 21,878 | 7,620 | 65.2% |
| Elapsed median and range, seconds | 3.676 (3.495–4.099) | 1.437 (1.166–2.233) | 60.9% |
| Peak RSS median and range, MiB | 105.05 (98.75–105.38) | 83.02 (77.66–83.09) | 21.0% |

Keep the load-scoped read. The ordered section results matched in the
behavior tests, and the trial lowered both fetch count and peak memory on
this specimen. The measured scope is a local, warm-file-cache macOS load
with no concurrent application activity inside the measured process.
The probe does not establish iOS memory headroom, cold storage latency or
CloudKit delivery performance.
