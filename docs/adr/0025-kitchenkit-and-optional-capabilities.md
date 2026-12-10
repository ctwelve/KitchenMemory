# ADR 0025: Keep Kitchen meaning and integrity independent of optional capabilities

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted, implemented in [the package architecture](../implementation-architecture.md#compiler-boundaries)
- Date: 2026-12-10
- Delivery: [#347](https://github.com/ctwelve/KitchenMemory/issues/347)

KitchenKit owns the meaning, integrity and evolution of Kitchen data.
An optional module can acquire, analyze, enrich or export content by using
[KitchenKit](0024-package-kitchenkit.md). Removing that module must leave
accepted content readable and the Kitchen's ordinary operations correct.

## Apply the distinction

- A card reader or webpage importer can propose a Recipe Editing Draft.
  KitchenKit owns the reviewable content, provenance, receipt identity,
  frozen first Save, publication and recovery. Evaluate existing web
  retrieval and interpretation as the first real separation exercise.
  Preserve current web import behavior whichever organization wins.
- A publisher's dietary statement belongs to a Recipe Revision. KitchenKit
  preserves wording, basis, attribution and the need for renewed review
  after ingredients, pinned Revisions or yield change. Nutrition estimates
  and allergen or gluten assessments are optional analyses. Their absence
  conveys no assurance. See [attributed claims](../recipe-domain-model.md#attributed-recipe-claims).
- The host owns native interactions, authentication presentation, scene
  lifetimes and consent. KitchenKit enforces ownership, [sharing permissions](0026-kitchen-sharing-before-1-0.md)
  and the validity of accepted evidence, including changes proposed by an
  optional module.

## Portability during development

Provide a user-initiated Recipe export using standard JSON packaged in ZIP.
An app-private KM module can own the encoding. KitchenKit supplies the
authorized Recipe content and its meaning. Describe the included scope,
format version, provenance, referenced media and any omissions. Keep private
working state and unrelated Kitchen content out of the archive. Broader
backup and reimport decisions remain with
[the portability workstream](https://github.com/ctwelve/KitchenMemory/issues/194).

This gives early users a way to keep their Recipes while storage changes.
It creates no guarantee that old development stores will reopen. Preserve
[ADR 0016](0016-alpha-data-contract-and-beta-stabilization.md)'s distinction
between disposable alpha data and stabilization at beta. Owner isolation,
privacy, accepted evidence in the current model and the constraints on
published CloudKit records apply throughout.
