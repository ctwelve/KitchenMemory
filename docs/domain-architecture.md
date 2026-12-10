# Domain architecture

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted direction
- Date: 2026-08-10

## Purpose

Kitchen Memory separates cooking concepts from storage and synchronization.
The domain describes what the household means; persistence records describe how
that meaning is stored; synchronization describes how stored changes move among
devices and people.

```text
KitchenKit — Domain responsibility
        ↓
KitchenKit — Logic and domain-facing repository seams
        ↓
KitchenKit — Persistence adapters
        ↓
Core Data and CloudKit
```

Domain values never expose Core Data object identity, `CKRecord.ID`, database
scope, or merge bookkeeping. Every durable domain entity has an application-
owned stable identifier that survives export, import, storage migration, and
synchronization changes.

## Kitchen boundary

`Kitchen` is the ownership and collaboration boundary. Recipes, ingredient
vocabulary, pantry knowledge, organization, plans, sessions, sources, and media
belong to a kitchen.

A kitchen is not one large in-memory or persisted object containing all of that
data. Top-level aggregates are loaded and saved independently and carry a stable
`kitchenID`. This prevents one edit from making the entire kitchen a conflict or
serialization boundary.

```text
Kitchen
├── KitchenMember[]
├── Recipe[]
│   └── RecipeRevision[]
│       ├── RecipeIngredient[]
│       └── InstructionStep[]
├── Ingredient[]
│   └── PantryItem
│       └── PantryHolding[]
├── PlannedCook[]
│   └── PlannedCookOperation[]
├── CookingSession[]
│   ├── ExecutionSnapshot
│   ├── SessionFact[]
│   └── SessionClosure?
├── SourceCapture[]
├── MediaAsset[]
├── Folder[]
├── SmartFolder[]
└── Tag[]
```

This is a conceptual model. Shared membership, normalized Ingredients and pantry
holdings remain future work. The [store inventory](implementation-architecture.md#persistence)
lists implemented record families.

## Aggregate boundaries

| Aggregate | Responsibility |
| --- | --- |
| `Kitchen` | Stable household identity, name, and kitchen-wide policy |
| `Recipe` | Durable identity of a maintained dish and its revision history |
| `RecipeRevision` | One intended recipe representation: metadata, yield, ingredients, instructions, and attachments |
| `Ingredient` | Kitchen-scoped normalized ingredient concept and aliases |
| `PantryItem` | Kitchen knowledge about one ingredient and its holdings |
| `PlannedCook` | Pinned Revision, yield, readiness, purchases and Session links |
| `CookingSession` | One actual performance, immutable context, accepted activity, and optional outcome |
| `SourceCapture` | Preserved source evidence and provenance |
| `MediaAsset` | Stable media identity and managed content |
| `Folder` and `Tag` | Primary placement and classification |
| Smart Folder | Saved live query over Recipes and organization |

References across aggregates use stable domain identifiers. Child values that
only make sense within one parent, such as an instruction step or pantry
holding, may be owned and mutated through that aggregate.

## Recipe identity and history

`Recipe` is the durable identity people organize, search for, and refer to.
`RecipeRevision` contains the maintained content at a point in time. Planned
cooks and cooking sessions retain the specific revision they used so that
history remains intelligible after later edits.

The authored language of that content belongs to the revision, not to the
application's current locale. `RecipeRevision.contentLanguage` is an optional
canonical BCP 47 language tag so existing content may remain explicitly unknown,
imports can preserve source language when available, and localized bundled
recipes do not lose their language after persistence. Display-language selection
and localized interface strings remain outside the domain.

Creating a revision is an intentional domain action. Core Data save history and
CloudKit conflict metadata are implementation details and do not substitute for
recipe revisions.

A Recipe is born only when its first explicit Save Revision operation succeeds.
Each immutable Revision names zero, one, or many parent Revisions. Immutable
Selection evidence, not a clock, revision number, device, delivery order, or
mutable pointer, determines which existing Revision is presented as current.
Concurrent branches survive until a person chooses one existing Revision or
saves a multi-parent reconciliation. Deletion and restoration form a separate
disposition history, and pruning leaves compact anti-resurrection evidence.
The evidence format and authority backfill are described in the
[Recipe authority V5 persistence contract](recipe-authority-v5-schema.md).

## Cooking Session evidence

A `CookingSession` is one device-independent performance of one retained recipe
revision. Its root captures a canonical `ExecutionSnapshot` containing the
material needed to understand that performance even when the recipe changes
later. Snapshot ingredient and instruction identities belong to the Session;
optional source identities preserve provenance without making the mutable recipe
the authority for historical meaning.

Accepted activity is an unordered retained evidence set: immutable `SessionFact`
values form a causal graph rooted at the Session, and an optional
`SessionClosure` commits the exact snapshot digest, causal heads, closed
projection digest, and outcome. Delivery order and exact physical duplicates do
not affect reconstruction. Concurrent facts preserve independent work and expose
competing values as typed conflicts. Stop and Resume are activity facts;
Finished is absorbing and comes only from a valid Closure. Evidence arriving
outside that Closure remains retained as late evidence and cannot silently alter
the finished projection. Continuing begins a new Session with paired source
provenance and a copied, explicitly mapped baseline.

Deletion is a separate disposition graph. It hides neither Session evidence nor
conflict state, restoration must explicitly descend from the deletion it
resolves, and concurrent deletion/restoration is surfaced as needing attention.
The projector has exactly three result classes: a complete Session projection,
`UnavailableSession` for retained evidence the current reader cannot yet
reconstruct, or `SessionRecovery` for invalid or contradictory evidence. It does
not synthesize a plausible partial Session.

## Persistence boundary

Core Data adapters map record families to domain values, preserving product
invariants even when managed storage cannot enforce uniqueness or requires
optional fields. The [implementation guide](implementation-architecture.md#persistence)
owns schema versions and source layout.

## Synchronization and portability

[Personal iCloud](personal-icloud-synchronization.md) uses Core Data
CloudKit mirroring. [ADR 0004](adr/0004-apple-persistence-and-portability.md) leaves
shared Kitchen transport open. Its planned interchange format must preserve
stable identities, authored content, source evidence, provenance and media
for the exported scope, independently of Core Data and CloudKit.

## Module organization

The current framework organizes Domain, Import, Logic and Persistence in
one Swift module. [ADR 0024](adr/0024-package-kitchenkit.md) retains one
public KitchenKit product while allowing internal package targets to enforce
dependency direction. [ADR 0025](adr/0025-kitchenkit-and-optional-capabilities.md)
keeps optional acquisition, analysis and export outside the rules that give
Kitchen data meaning. [ADR 0026](adr/0026-kitchen-sharing-before-1-0.md)
requires working multi-person access in KitchenKit before 1.0.
