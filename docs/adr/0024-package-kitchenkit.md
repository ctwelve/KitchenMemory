# ADR 0024: Distribute KitchenKit as one Swift package product

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted, implemented in [the package architecture](../implementation-architecture.md#compiler-boundaries)
- Date: 2026-12-10
- Delivery: [#347](https://github.com/ctwelve/KitchenMemory/issues/347)

Kitchen Memory, the schema tools and future apps need one way to use the
same Kitchen rules and compiled model. Develop KitchenKit as a source Swift
package in this repository, then move it to its own repository as soon as
the restructuring is qualified. Consumers select one library product and
write `import KitchenKit`.

## Why one product can contain multiple targets

[ADR 0012](0012-consolidate-business-code-in-kitchenkit.md) removed the need
for callers to understand four separately linked products. Keep that gain.
Amend its single-compiler-module constraint to allow private implementation
targets. A compiler can reject a dependency on storage from domain code on
every build, even when a contributor misses the rule.

Start with the direction of dependencies. For example, organization filters
use a Recipe paired with its selected Revision, a value currently declared
beside the persistence protocol. Move such values to the responsibility that
owns their meaning before enforcing the split. Keep persistence and native
presentation out of domain rules. Test permitted collaboration and forbidden
imports or access from a clean build. A directory name alone does not
justify a target. Keep a split when it enforces a useful rule without
forcing callers to import internals or learn duplicate types.

Retain [ADR 0023](0023-interface-first-source-organization.md) organization
inside each library. Keep target names and the final graph open for review.
Keep public documentation and examples at the consumer entry point. Give
each framework a DocC guide to purpose, entry points, usage and resources.

## Ownership and qualification

- KitchenKit declares its direct dependencies. Let SwiftPM resolve their
  transitive dependencies. A host still declares products it uses directly,
  including [UndoKit](0022-shared-durable-undo-framework.md) for native
  history integration. Preserve UndoKit's independent distribution.
- KitchenKit owns resource lookup and the versioned model for all clients.
  A package target may own a resource bundle. Consumers must not guess its
  path or carry a second model. This amends the framework-bundle assumption
  in [ADR 0004](0004-apple-persistence-and-portability.md).
- Start the trial with dynamic linkage to isolate packaging changes.
  Source distribution carries no binary compatibility promise. Verify the
  package in ordinary clients, the app, signed tools, archives and the
  [unhosted coverage gate](0007-business-logic-coverage-and-ui-smoke-tests.md).
  Keep development schema administration unavailable in production.
- Before extraction, prove a clean checkout can resolve and build the
  package independently. Move its tests, model, resources and documentation
  with it. Switch consumers to the verified external revision and remove
  the local copy. Maintain one source of truth throughout the handoff.
