# CloudKit Production-container schema administration

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

This Mac tool selects `KitchenMemorySchemaV7` and initializes only the
**Development environment of the Production container**. It has no Production
deployment operation. It is outside the app project, schemes and test plans.

The [original V7 procedure](../../docs/history.md#cloudkit-deployments) belongs to
0.3.0. Building the tool today uses shared Recipe record declarations from
this checkout and omits families introduced after V7. Follow the
[candidate schema workflow](../../docs/personal-icloud-synchronization.md#development-schema-workflow)
before using it for another release.
