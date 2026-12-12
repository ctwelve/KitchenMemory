# ADR 0027: Choose modules for safety, correctness and clarity

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted
- Date: 2026-12-12

Apply this rule across Kitchen Memory products, including the app, KitchenKit,
companion apps, optional capabilities and supporting tools.

## What a module should accomplish

- **Safety.** Identify a mistake that the interface prevents or makes harder.
- **Correctness.** Give one owner responsibility for a rule and test it
  through that interface. Include a refusal or recovery case.
- **Clarity.** Identify what callers no longer need to know or coordinate.

For example, KitchenDocuments checks the size and structure of supplied
JSON-LD without access to a Kitchen. Test that an oversized or excessively
nested document is refused even when its syntax is valid. Callers can use
the result without duplicating the scanner. KitchenKit remains responsible
for turning admitted material into a reviewable Recipe Editing Draft and
for enforcing the rules of acceptance.

## When to add a target

A separate compiler target earns its place when it enforces a useful
dependency or access rule behind a smaller interface. Verify that intended
use works and forbidden access fails. Preserve one KitchenKit product and
keep package implementation types private to their owners.

The [existing target trial](../implementation-architecture.md#compiler-boundaries)
found that splitting operations from persistence would expose shared
transaction evidence or duplicate interfaces. Keep those decisions together
until a narrower interface can own them. Build timings alone cannot establish
that a split improves the design.

This extends [interface-first organization](0023-interface-first-source-organization.md)
and [KitchenKit packaging](0024-package-kitchenkit.md). It preserves
[KitchenKit's responsibility for Kitchen integrity](0025-kitchenkit-and-optional-capabilities.md)
when an optional capability is removed.
