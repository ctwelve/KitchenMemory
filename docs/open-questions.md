# Open questions

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

The [roadmap](https://github.com/ctwelve/KitchenMemory/issues/190) owns priority.
The [product contracts](README.md#product-contracts) cover current behavior.

## Acquisition and portability

[Acquisition](https://github.com/ctwelve/KitchenMemory/issues/196) and
[portability](https://github.com/ctwelve/KitchenMemory/issues/194) remain separate decisions.

- How should a person compare a changed source with a Recipe they have edited?
- Which source material and private attachments should travel with an export?
- Which feed formats and polling model are worth supporting first?

## Parsing and import

- Which additional ingredient forms should the [local parser](localization-architecture.md#ingredient-recognition) recognize?
- How should parser confidence be calculated and communicated without creating a
  cleanup chore?
- When several `Recipe` objects exist, what ranking signals are reliable?
- When should a person be offered a local copy of a remote image?

## Organization

- Which recipe classifications deserve structured fields in addition to tags?

## Platform

[Shared Kitchen design](https://github.com/ctwelve/KitchenMemory/issues/200)
informs the [pre-1.0 KitchenKit sharing requirement](adr/0026-kitchen-sharing-before-1-0.md).
The transport and person-facing interactions remain open.

- Which combination of Core Data mirroring and direct CloudKit APIs best supports a shared Kitchen?
- How should a shared Kitchen map to CloudKit record zones or hierarchies?
- Which collaboration conflicts require visible domain-level resolution rather
  than ordinary persistence merging?
- Which stable identifiers and commands should form the first AppleScript
  dictionary?
- Should unattended folder ingestion run inside the app, through a separate
  command-line companion, or both?

## Fuzzy pantry—deliberately deferred

[Manual planning](planned-cooks.md) works independently of [pantry observations](fuzzy-pantry.md).

- Which qualitative amount vocabulary feels natural: `a little`, `some`,
  `plenty`, or ingredient-specific alternatives?
- Can one holding combine an exact container count with a fuzzy contents amount
  without making ordinary entry cumbersome?
- Is “usually have” a property of an ingredient, a household preference, or a
  replenishment policy on the kitchen's pantry item?
- Does cooking automatically change pantry state, suggest a change, or leave it
  untouched?
- How quickly does pantry knowledge become stale?
- Can the app provide useful shopping advice without requiring users to maintain
  it after every meal?
- When do two observations represent separate holdings versus duplicate records
  of the same physical package?
- Should pantry cleanup be periodic, event-driven, or only user-initiated?

## Cooking sessions and recipe evolution

- When are repeated observations useful enough to suggest a Recipe change?
- Who may adopt Session photos in a shared Kitchen?
- Should video have a different retention or synchronization policy?
- Do household ratings, comments and reactions need distinct identities?

## Beyond individual Plans

- Which compatible quantities may combine across Plans without losing their origins?
- Should advance preparation be authored, derived from steps, or both?
- How should undated Plans coexist with a weekly calendar?
