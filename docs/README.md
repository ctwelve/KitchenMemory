# Kitchen Memory development documentation

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Use this map to load the guidance for the work at hand. Current contracts and
accepted decisions govern implementation; targeted research and links to Git
history provide background when needed. GitHub Issues owns the live plan and dependencies. The root
[README](../README.md) describes the published alpha and downloads.

## Start here

| Work | Read |
| --- | --- |
| Understand the product | [Product brief](product-brief.md), then [doctrine](product-doctrine.md) |
| Name or change concepts | [Domain vocabulary](../CONTEXT.md), [domain architecture](domain-architecture.md), relevant [decisions](adr/README.md) |
| Find code ownership | [Implementation architecture](implementation-architecture.md), then the [KitchenKit](../KitchenKit/KitchenKit.docc/KitchenKit.md) or [app](../KitchenMemory/Documentation.docc/Documentation.md) DocC guide |
| Build or validate | [CI and test contract](continuous-integration.md); [Xcode agent workflow](agents/xcode.md) for signed native tests; [Tools](../Tools/README.md) for repository verification and scoped development utilities |
| Prepare or publish a release | [Release engineering](release-engineering.md), [preparation loop](release-preparation.md) |
| Maintain these docs | [Routing and validation contract](documentation-maintenance.md) |

## Product contracts

- Recipe content: [structured draft history](recipe-draft-history.md), [domain model](recipe-domain-model.md), [web import](web-import.md), [private media](recipe-media.md).
- Recipe authority: [V5 storage contract](recipe-authority-v5-schema.md), [reconciliation](recipe-reconciliation.md), [deletion and restoration](recipe-disposition.md), [retention and Recovery](recipe-retention.md).
- Organization: [native library](recipe-library-organization.md), [Folders](folders.md), [Tags](tags.md), [reversible sample pack](sample-pack.md).
- Planning and shopping: [Planned Cooks](planned-cooks.md).
- Cooking: [device-local timers](cooking-session-timers.md), [measurement conversion](measurement-conversion.md), [Sessions](cooking-sessions.md), [private Session photos](cooking-session-photos.md), [agreed interface](cooking-session-interface.md), [history acceptance](cooking-session-history-acceptance.md) (completed native walkthrough), [V3 storage contract](cooking-session-v3-schema.md).
- Storage operation: [personal iCloud](personal-icloud-synchronization.md), [records maintenance](records-maintenance.md).
- Person-facing policy: [public privacy commitment](../PRIVACY.md), [privacy engineering](privacy.md), [naming and voice](naming.md).

## Engineering contracts

- [Apple platform direction](apple-platform.md)
- [Agreed UndoKit architecture](adr/0022-shared-durable-undo-framework.md) — accepted operation policy and remaining app-wide delivery gate
- [UndoKit integration and qualification](undokit-integration.md) — Folder/Tag and Session progress/scale/Outcome integration, persistence compatibility, native proof harness and historical evidence
- [Localization and authored resources](localization-architecture.md), [expansion qualification](localization-expansion-qualification.md)
- [Accessibility and alpha/beta acceptance](accessibility-engineering.md)
- [Dependency inventory](../DEPENDENCIES.md) and [AI use](../AI.md)
- [Repository agent instructions](../AGENTS.md), [domain routing](agents/domain.md), [issue workflow](agents/issue-tracker.md), [triage labels](agents/triage-labels.md)

## Future direction

These are design inputs, not claims about shipped features or implementation
queues. The [live roadmap](https://github.com/ctwelve/KitchenMemory/issues/190) owns priority and dependencies: [open questions](open-questions.md), [workflow exploration](workflows.md), and [fuzzy pantry](fuzzy-pantry.md) describe the remaining design space.

## Accepted architecture decisions

The [decision index](adr/README.md) includes current decisions, amendments, and
superseded records. Consult the decisions for the boundary being changed.

## Research records

The [research index](research/README.md) routes capability investigations and
synthetic experiments. Recheck evidence before adopting an old recommendation.

## Release records and milestone history

The [history index](history.md) links completed release notes, candidate evidence,
roadmaps and validation records at fixed Git commits. Load those records only
when revisiting their evidence. Current feature acceptance stays local until
the feature is integrated.
