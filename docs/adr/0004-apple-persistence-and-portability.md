# ADR 0004: Use Core Data, CloudKit, and versioned import and export

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->


- Status: Accepted
- Date: 2026-08-10

Amended 2026-12-09 in [#325](https://github.com/ctwelve/KitchenMemory/issues/325).
Core Data replaces SwiftData for local storage and private mirroring. This
amendment also updates the adapter references in ADRs 0003, 0010 and 0011.
The domain boundary and Session envelopes stand.

Amended 2026-12-10 by [ADR 0024](0024-package-kitchenkit.md) for resource
ownership, [ADR 0025](0025-kitchenkit-and-optional-capabilities.md) for
Recipe export and [ADR 0026](0026-kitchen-sharing-before-1-0.md) for the
pre-1.0 sharing requirement.

## Context

Kitchen Memory is intended to feel native on Apple platforms. People expect
their private data on all their devices and a Kitchen to be shareable with other
household members. They also need a durable way to retain and move their content
without treating the application's private database as a public file format.

The app and release administrator selected different SwiftData schemas.
Shared record declarations could also change what a historical version meant.
Maintaining one compiled model makes the candidate inspectable by both hosts,
at the cost of explicit mapping and managed object context lifetimes.

## Decision

KitchenKit owns one versioned Core Data model in Xcode. Load it from the
KitchenKit-owned bundle for the app, tests and schema tools. Keep managed objects
and contexts inside persistence. Use `NSPersistentCloudKitContainer` for
one person's private database and retain the same local store when sync is off.

Kitchen remains the collaboration boundary. Scalar identities do not establish
CloudKit relationships or share membership. Select the sharing mechanism after
a two-account Development prototype tests participation, permissions, new evidence,
offline edits and revocation. Deliver and verify KitchenKit sharing before
1.0. One share per Kitchen remains a hypothesis.

Compare the candidate with deployed definitions before freezing it. Evolve
published CloudKit types and fields additively. Never repurpose them.
[ADR 0016](0016-alpha-data-contract-and-beta-stabilization.md) governs local
compatibility during alpha and migration-compatible evolution from beta.

Provide documented, versioned import and export formats as the content-
sovereignty mechanism. Portable data is expressed in domain terms and includes
the stable identities, provenance, source evidence, and media appropriate to the
exported scope.

## Consequences

- The application can use native local persistence, observation, and iCloud
  capabilities.
- CloudKit schema constraints must influence persistence records before a
  production schema is promoted.
- Multi-person sharing remains an explicit product and sync responsibility.
- The personal-sync adapter does not determine the later sharing transport.
- Export formats require versioning and migration independently of Core Data.
- Replacing or supplementing persistence technology does not require changing
  the domain model.
