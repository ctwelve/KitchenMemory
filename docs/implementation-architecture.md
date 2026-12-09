# Implementation architecture

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Kitchen Memory has one native multiplatform `KitchenMemory` application and one
presentation-independent `KitchenKit` framework. Both platform products consume
the same core; source folders are responsibility boundaries, not Swift modules.
For symbol entry points, use the [KitchenKit](../KitchenKit/KitchenKit.docc/KitchenKit.md)
and [application](../KitchenMemory/Documentation.docc/Documentation.md) DocC guides.

## Source organization

[ADR 0023](adr/0023-interface-first-source-organization.md) organizes source into
`Interface/`, `Modules/`, and `Resources/` so readers can start with contracts and
descend into implementation. These directories do not create Swift modules or
new link products. Public declarations retain their existing visibility and
behavior. Swift declarations that need colocated private state or naturally
small bodies stay together in `Interface/`; standalone internal implementation
and helpers live in `Modules/`. No forwarding types are required by the layout.

## Target organization

| Target | Product |
| --- | --- |
| `KitchenMemory` | native multiplatform application |
| `KitchenKit` | framework |
| `KitchenMemoryTests` | hosted unit tests |
| `KitchenMemoryUITests` | UI navigation tests |
| `KitchenKitTests` | unhosted unit tests |

### KitchenKit responsibilities

KitchenKit keeps four responsibilities beneath `Interface/` and `Modules/`:

| Responsibility | Ownership |
| --- | --- |
| `Domain` | Values, identities, invariants, evidence projections |
| `Import` | Bounded webpage retrieval and deterministic Schema.org normalization |
| `Logic` | Product intentions, editing drafts, library and Session operations |
| `Persistence` | Domain-facing repository interfaces, SwiftData adapters, local stores, managed CloudKit |

The app imports KitchenKit; Domain has no presentation or storage-framework
identity. Import produces reviewable candidates and source evidence without
saving. Logic coordinates product operations; Persistence fulfills domain-facing
repository contracts. SwiftUI, UIKit, and AppKit remain outside KitchenKit.
Package choices and linkage exceptions live in [DEPENDENCIES.md](../DEPENDENCIES.md).

Cooking Session history refresh crosses `CookingSessions.history()` once. Both
repository adapters classify each retained Session once per read and return
complete classifications, Closure-based ordering, and Recipe associations from
the same evidence pass. The returned value has no lifetime beyond its caller's
observed presentation state; no persistent cache or new authority is introduced.
Recipe history and sidebar associations reuse that value until the next explicit
or external-store refresh. Read failures preserve the last complete presentation,
and accepted Start/Continue commands refresh their retained associations.

### Import implementation

`Interface/Import/SchemaOrgRecipeImporter.swift` owns configuration and the public
captured-HTML/JSON-LD entry points. `Modules/Import/` keeps ordered candidate
discovery, HTML scanning, bounded JSON admission, Schema.org field/content
normalization, and retained-output accounting separate by responsibility. These
helpers share the same import limits; hitting a resource ceiling still invalidates
the whole candidate result. None performs network access or persistence.

### Application presentation taxonomy


Application Swift sources retain feature and responsibility homes inside the one
multiplatform `KitchenMemory` target:

```text
KitchenMemory/
├── KitchenMemoryApp.swift   native application entry point
├── Interface/              callable contracts, grouped by module
│   ├── CookingSession/     Session operations and local-store contracts
│   ├── Settings/           preference capabilities
│   └── Samples/            bundled Recipe values and catalog entry points
├── Modules/
│   ├── Composition/        launch policy, runtime, shell and navigation
│   ├── RecipeLibrary/      browsing, editing, importing and scaling
│   ├── CookingSession/     active work, history, recovery and delivery
│   ├── Settings/           preferences, privacy, sync and reset
│   ├── Startup/            loading, failure and sample decisions
│   ├── SharedPresentation/ localization and shared display help
│   ├── Samples/            bundled Recipe provider
│   └── PlatformAdapters/   store refresh and native bridges
├── Resources/              catalogs, assets, launch files and configuration
└── Documentation.docc/     source entry-point guide
```

Application-internal protocols remain internal in `Interface/`. Views and
observable presentation implementations remain in their owning `Modules/`
folders. The synchronized source root still owns the same files and resources;
resource bundle names and lookup remain unchanged. Hosted tests retain their
existing feature/responsibility organization under `KitchenMemoryTests/`.

The project-structure contract checks the interface and implementation homes,
allows only the application entry point as root Swift source, and rejects Swift
source in `Resources/` or presentation-framework imports in KitchenKit. A private
`KitchenUI` framework should be reconsidered only for a second real consumer,
a distinct dependency footprint, independent evolution, or measured build cost.
Source organization alone does not require a separate target.

The shared SwiftUI interface remains provisional under
[ADR 0006](adr/0006-shared-ui-for-foundation-slices.md). Platform-specific
presentation may replace it without moving business rules into the app or
creating a target before a real independent consumer exists.

## Build environments


Project-level `.xcconfig` files define operational policy independently of
target implementation details:

| Configuration | Intended action | Personal CloudKit | Optimization |
| --- | --- | --- | --- |
| `Debug` | local diagnostics and previews | off | debug |
| `Develop` | ordinary developer runs and schema exercises | development | debug |
| `Testing` | deterministic business-logic and integration tests | off | debug |
| `Production` | profile, archive, and distribution | production | release |
| `ProductionTesting` | production UI-validation host only | off | release |

`ProductionTesting` is deliberately non-distributable. It retains production
compiler behavior while admitting disposable automated-test storage that is
disabled in the actual `Production` application. The saved `KitchenMemory`
scheme uses `Testing` for its default Test and Analyze actions, `Develop` for Run,
and `Production` for Profile and Archive. Its plan runs hosted tests and UI
smoke together on either native destination; the UI harness selects disposable
storage through its launch arguments. A release-equivalent UI validation run may
select `ProductionTesting` explicitly.

KitchenKit is an ordinary dynamic framework. Every project configuration sets
`MERGED_BINARY_TYPE = none`; the application explicitly embeds and signs the
framework in its standard Frameworks directory. App and framework select the
Collections umbrella product independently, and optimized framework tests link
it explicitly for `@testable` storage metadata. Hosted app tests continue to
resolve KitchenKit through their application bundle loader.

Automatic merging was removed after Xcode 27 produced duplicate debug-map
records for shared package objects and coverage runtime objects. The controlled
comparison and local validation are recorded in
[the completed CI investigation](https://github.com/ctwelve/KitchenMemory/blob/f3592ce39af63b737b49ae7dee80cd558cc64b2a/docs/continuous-integration.md#collections-umbrella-and-merged-debug-map-follow-up-2026-09-25).
Localization-catalog embedding scripts retain their established ordering before
Sources, Frameworks, and Resources; the checker continues to freeze that ordering.

Production retains automatic signing but does not pin an Apple Development
identity. Xcode therefore remains responsible for selecting the appropriate
distribution credentials during archive export.

## Application composition and durable intentions

`KitchenMemoryApp` delegates preparation to `AppStartupCoordinator`, then
`AppRuntime`. One `AppLaunchPlan` combines store mode, sample fixtures, sync
status, Settings availability, and authorized development administration. The
runtime creates `PreparedApp`, which retains the container, repositories,
Recipe Library and Session projections, preferences, and external-change/cloud
observers for their full lifetimes. Startup exposes prepared or unavailable
state with retry; test hosts select explicit disposable storage.

`KitchenPreferencesStoring` owns application preference storage. Launch-time
cloud selection remains available before Kitchen preparation; composition binds
`OrganizationPreferencesStoring` only after resolving owner/store scope and
Kitchen identity. Settings and organization presentation share that observable
capability, including feature visibility, scoped expansion, and expansion reset.
Production uses local-only typed Defaults keys; disposable graphs use retained
in-memory preferences. App-owned Cooking Session delivery retains pending
commands and retry separately from preferences and presentation. See [the dependency inventory](../DEPENDENCIES.md) for the
small adoption of legacy dotted preference keys required by Defaults.

`RecipeLibraryModel` crosses the deep `RecipeLibrary` seam for durable library
intentions. `RecipeDrafts` owns device-local Recipe Editing Draft membership,
contents, recovery, persistence, and frozen-command publication;
`FileRecipeEditingStore` owns atomic encoding and legacy restoration. The app's
`RecipeEditingModel` adapts bindings and discard presentation. Reset purges local
drafts before shared Kitchen contents. Recipe creation/editing is not a second
app-owned Save implementation.

`RecipeEditingDraft` also owns structured ingredient edits, section operations,
interpretation choices, and mode-completion reconciliation. It updates text and
structured contents together before notifying existing draft persistence; the
app supplies identity-based bindings and localized display wording.
`RecipeIngredientTextEditing` owns transient semantic snapshots and rebases later
precision adjustments over native undo/redo. A native control retains one editing
interface for its lifetime. Kit retires that interface on mode completion or
replacement content; the observable `ingredientTextEditorID` makes the app
recreate the native control, preventing delayed callbacks from reaching its
replacement. Native selection, composition, undo grouping/delivery, and styling
remain in the app. Live `session` and its ingredient representations are externally
read-only. Unrelated form bindings submit `updateRecipeDetails(from:)`; Kit copies
only editable non-ingredient fields, retaining ingredients and captured metadata.
Low-level text mutation and history rebasing are internal implementation details.

Recovery normalizes legacy representation mismatches inside Kit before exposing
a live draft, retaining structured precision and untouched text/proposals without
completing interpretation. Reconciliation retains pending text, row identities,
and proposals for untouched ingredients; selecting a whole Revision or ingredient
collection deliberately replaces them. Native history remains transient, and
neither the draft file version nor the published Revision format changes.

`RecipeLibraryNavigation` is the single accepted destination owner. Editor,
Session, finished observation, history return scope, Drafts, Deleted Items, and
Recovery are mutually exclusive destinations. Leaving an editor requires the
local persistence check. Each accepted transition also selects its browsing
context and content/detail focus intent; browsing Recipes differs from opening
the selected Recipe even when the destination value is unchanged. Rejected
navigation preserves context, selection, anchors, and focus. Navigation never
emits Stop or Finish, and rejecting navigation cannot undo an accepted Session
command or re-stage its retired identity.

Native window adapters map the accepted focus intent to a compact split-view
column. They continue observing shared destination changes, while an explicit
repeat action applies focus only in its originating window. There is no shared
focus-event counter or broadcast of window effects. Sidebar presentation, sheets,
column visibility, and layout direction remain window-owned.

`CookingSessionPresentationModel` projects the separate `CookingSessions` Logic
interface. Queries use retained Session provenance rather than joins through
currently visible Recipes. App-owned `CookingSessionDelivery` owns staging,
ordered retry, terminal classification, retirement, and acceptance-required Entry
draft mutations. It is the single in-memory owner of pending commands and Entry
drafts, using the existing production or volatile presentation store. Final
identities are stored before submission; accepted draft effects are stored
before command retirement. Presentation consumes typed results and retains
selection, navigation, dialogs, visits, and optimistic projections. A navigation
veto cannot undo delivery acceptance or re-stage a retired command.
Progress and scale project optimistically over the immutable snapshot; relaunch
retries the same intentions. A definitively rejected command against an already
Finished Session clears its impossible identity while retaining exact Entry
text separately for explicit continuation, confirmed copy, or discard.
Unsubmitted Entry drafts and local visit/nudge timestamps do not create Facts,
prove synchronization, or authorize lifecycle. See [Cooking Sessions](cooking-sessions.md).

Views bind to projections and workflow values, localize typed failures, and own
transient presentation. They do not coordinate repository transactions or
reconstruct evidence. Container width selects Compact, Regular, or Wide Session
composition while stable snapshot row identities survive recomposition.

## Persistence

`SwiftDataRecipeRepository` and `SwiftDataCookingSessionRepository` are separate
main-actor adapters over the same container. Callers receive domain values and
classified evidence, never live SwiftData records. Each transaction uses its
actor-bound context; background work cannot move records between actors.

`SwiftDataRecipeRepository` retains its public operations and isolated transaction
boundary in `Interface/Persistence/`. Its context-bound implementation lives in
`Modules/Persistence/`: `RecipePayloadStore` owns deployed payload encoding and
reconstruction, `RecipeAuthorityReader` assembles retained evidence,
`RecipeAuthorityWriter` validates and accepts immutable commands, and
`KitchenRecordStore` handles Kitchen ownership and convergence. Each helper uses
the repository's exact context; a write constructs a fresh repository and helper
set inside the existing isolated-write lifetime. Codecs and managed records remain
internal, and this separation does not change stored formats or schema membership.
Immutable commands, exact retries, duplicate/collision handling, and partial
CloudKit delivery are resolved behind these interfaces.

Recipe authority adapters explicitly implement Save, Selection, head reads,
projection, and ownership convergence or reject unsupported operations. The
pair-based bulk/sample Save path uses the same authority writer; it is no
fallback for command Save. Retained V5 backfill and payload decoding are still
required. Session repository transactions preserve the complete V3 append
boundaries and delegate product meaning to the evidence projector.

The store's current schema is `KitchenMemorySchemaV10`. The model families are cumulative.
V2 adds Recipe disposition, V3 Session evidence, V4 ownership,
V5 Recipe authority, V6 private image payloads, V7 organization evidence, and
V8 [Planned Cook evidence](planned-cooks.md), V9 [Smart Folder definitions](recipe-library-organization.md) and V10 [Session photos](cooking-session-photos.md).
The pre-1.0 Recipe records now retain optional attribution, ingredient
alternative membership and component metadata. These fields change model
hashes even in older schema declarations that share those record classes.
The current-format round trips and additive family tests exercise this tree.
Earlier development stores may need to be recreated. Preserve valued data
before opening an older store with this build.

See [V5 authority](recipe-authority-v5-schema.md), [V3 Sessions](cooking-session-v3-schema.md),
[media](recipe-media.md), [Folders](folders.md), [Tags](tags.md), and
[maintenance](records-maintenance.md). Schema membership does not prove that an
arbitrary alpha store can migrate; retained fixtures and ADR 0016 define that
boundary.

SwiftData owns transport. Persistence uses Core Data for public managed-store
notifications/development schema initialization and CloudKit for account status.
The app consumes plain refresh and status signals. V4 ownership convergence
claims only eligible unowned legacy Kitchens; an explicitly different owner
stops mutation. Ordinary personal-cloud launches and explicit local-only/test
stores follow [personal iCloud synchronization](personal-icloud-synchronization.md).

<a id="localization-resources"></a>
<a id="sample-resources"></a>
<a id="sample-image-specifications"></a>
<a id="tests"></a>

## Resources and tests

The synchronized `KitchenMemory/` root owns catalogs, starter documents,
preferences, privacy and license resources. SDK-qualified settings choose iOS
and macOS property lists and ordinary/testing entitlements; platform filters
exclude launch resources from Mac products. Resource language, sample identity,
onboarding, and photo specifications have one owner in
[localization architecture](localization-architecture.md).

Hosted tests mirror application ownership. KitchenKit tests cover Domain,
Import, Logic, Persistence, and Support; deterministic entropy seeds live in
`KitchenKitTests/Support/`. The [CI contract](continuous-integration.md) owns
scheme/plan membership, destination requirements, and exact durable coverage.
