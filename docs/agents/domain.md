# Find the relevant development guidance

Before changing domain concepts, architecture, or product behavior:

1. Use [the documentation map](../README.md) to find the affected contract.
2. Read [CONTEXT.md](../../CONTEXT.md) when naming or changing domain concepts.
3. Follow the relevant [accepted decisions](../adr/README.md), including their
   amendment or supersession notices. Surface conflicts instead of silently
   overriding a decision.

Read only the topical documents needed for the change. Research and milestone
records supply evidence, not current instructions; the live GitHub issue graph
owns implementation scope and prerequisites.

Repository documentation owns architecture, product contracts, policy, and
history. The existing [KitchenKit](https://github.com/ctwelve/KitchenKit/blob/main/KitchenKit.docc/KitchenKit.md)
and [application](../../KitchenMemory/Documentation.docc/Documentation.md) DocC
catalogs explain actual symbols, ownership, and code entry points. Keep those
small newcomer guides complementary to repository docs.

For skill-guided architecture and design, resolve the named skill from the
active agent's globally installed skill catalog. [AI use and skill attribution](../../AI.md#architecture-and-design-skills)
describes the project's extensive use of `mattpocock/skills`. For documentation
routing or validation changes, see [the maintenance contract](../documentation-maintenance.md).
