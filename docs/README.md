# Kitchen Memory development documentation

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Use this map to load the guidance for the work at hand. Current contracts and
accepted decisions govern implementation; targeted research and links to Git
history provide background when needed. GitHub Issues tracks the live plan and
dependencies. The root [README](../README.md) covers the published alpha and downloads.

## Start here

| Work | Read |
| --- | --- |
| Understand the product | [Product brief](product-brief.md), then [doctrine](product-doctrine.md) |
| Name or change concepts | [Domain vocabulary](../CONTEXT.md), [domain architecture](domain-architecture.md), relevant [decisions](adr/README.md) |
| Find code ownership | [Implementation architecture](implementation-architecture.md), then the [KitchenKit](https://github.com/ctwelve/KitchenKit/blob/main/KitchenKit.docc/KitchenKit.md) or [app](../KitchenMemory/Documentation.docc/Documentation.md) DocC guide |
| Build or validate | [CI and test contract](continuous-integration.md); [Xcode agent workflow](agents/xcode.md) for signed native tests; [Tools](../Tools/README.md) for repository verification and scoped development utilities |
| Prepare or publish a release | [Release engineering](release-engineering.md), [preparation loop](release-preparation.md) |
| Maintain these docs | [Routing and validation contract](documentation-maintenance.md) |

## Product contracts

- Recipes — [content and components](recipe-domain-model.md), [draft history](recipe-draft-history.md), [private media](recipe-media.md).
- Acquisition and discovery — [web import](web-import.md), [Shortcuts and Spotlight](web-import.md#shortcuts-and-spotlight), [Safari follow-up](web-import.md#safari-button-capability-milestone).
- Recipe authority — [V5 storage](recipe-authority-v5-schema.md), [Save and reconciliation](recipe-reconciliation.md), [deletion, component merge and restoration](recipe-disposition.md), [retention and Recovery](recipe-retention.md).
- Organization — [native library and Smart Folders](recipe-library-organization.md), [Folders](folders.md), [Tags](tags.md), [sample pack](sample-pack.md).
- Planning and shopping — [Planned Cooks and Session handoff](planned-cooks.md).
- Cooking — [Sessions](cooking-sessions.md), [reading and interaction](cooking-session-interface.md), [measurement conversion](measurement-conversion.md), [timers](cooking-session-timers.md), [photos](cooking-session-photos.md), [V3 storage](cooking-session-v3-schema.md).
- Storage — [personal iCloud](personal-icloud-synchronization.md), [records maintenance](records-maintenance.md).
- Privacy and voice — [public privacy commitment](../PRIVACY.md), [privacy engineering](privacy.md), [naming and voice](naming.md).

## Engineering contracts

- [Apple platform direction](apple-platform.md)
- [Undo policy](adr/0022-shared-durable-undo-framework.md) and [UndoKit integration](undokit-integration.md)
- [Localization and authored resources](localization-architecture.md), [expansion qualification](localization-expansion-qualification.md)
- [Accessibility and alpha/beta acceptance](accessibility-engineering.md)
- [Dependency inventory](../DEPENDENCIES.md) and [AI use](../AI.md)
- [Repository agent instructions](../AGENTS.md), [domain routing](agents/domain.md), [issue workflow](agents/issue-tracker.md), [triage labels](agents/triage-labels.md)

## Future direction

[Open questions](open-questions.md), [workflow exploration](workflows.md) and
[fuzzy pantry](fuzzy-pantry.md) describe possible extensions. The
[live roadmap](https://github.com/ctwelve/KitchenMemory/issues/190) owns priority and dependencies.

## Decisions and evidence

- [Architecture decisions](adr/README.md) include amendments and superseded records.
- [Research](research/README.md) separates active investigations from archived studies.
- [History](history.md) links release records, prototypes and completed acceptance work.
