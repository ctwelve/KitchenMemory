# CloudKit Production-container schema administration

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

This Mac tool loads the current compiled KitchenKit model. It is outside the
app project, schemes and test plans. Its only CloudKit operation initializes
the **Development environment of the Production container**. Production
promotion remains manual.

## Read-only candidate comparison

From the reviewed candidate checkout, build both Mac tools with an Apple
Development identity. Supply the reviewed macOS archive for the Production
app’s provisioning profile. Use fresh build roots for each candidate.

```sh
export KM_PRODUCTION_ARCHIVE=/path/to/KitchenMemory.xcarchive
Tools/CloudKitProductionSchemaAdmin/build.sh
Tools/SessionCloudKitAcceptance/build.sh
/private/tmp/KitchenMemoryProductionSchemaAdminBuild/CloudKitProductionSchemaAdmin.app/Contents/MacOS/CloudKitProductionSchemaAdmin schema
Tools/CloudKitSchema/check.sh /private/tmp/KitchenMemorySessionAcceptanceBuild/DerivedData/Build/Products/Develop
```

Each `schema` command emits one JSON object with the loaded version, entities,
fields, defaults, relationships and ordered index elements. Inspection opens
no store. Binary defaults are base64, dates are seconds since the Foundation
reference date, and null means no default. Attribute types use Core Data’s
`NSAttributeType` raw values.

The check verifies both bundle signatures and compares the two reports with a
disposable in-memory app container from the supplied Develop products. It
requires the current Plan, Smart Folder, photo and Recipe fields. If using
custom build roots, export `KM_PRODUCTION_SCHEMA_BUILD_ROOT` and
`KM_ACCEPTANCE_BUILD_ROOT` and adjust the paths above. For a separate Swift
package checkout, set `KM_NUMERICS_SHIMS` to its `_NumericsShims/include`.

## Initialization boundary

Stop on a mismatch. Follow the [candidate schema workflow](../../docs/personal-icloud-synchronization.md#development-schema-workflow)
to compare deployed definitions and obtain release approval before using
`initialize --candidate <full-lowercase-commit>`. The commit labels the
operator’s evidence. The tool cannot verify that it matches the binary.
The [original V7 procedure](../../docs/history.md#cloudkit-deployments) belongs
to 0.3.0. Inspect historical candidates at their original commits.
