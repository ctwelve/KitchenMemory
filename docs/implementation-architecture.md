# Implementation architecture

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Kitchen Memory is a native multiplatform app. Both platforms use one dynamic
[KitchenKit package product](adr/0024-package-kitchenkit.md). Follow the
[KitchenKit](https://github.com/ctwelve/KitchenKit/blob/main/KitchenKit.docc/KitchenKit.md) and
[application](../KitchenMemory/Documentation.docc/Documentation.md) DocC guides
for entry points. [Optional capabilities](adr/0025-kitchenkit-and-optional-capabilities.md)
have separate ownership. [Shared Kitchen access](adr/0026-kitchen-sharing-before-1-0.md)
is a separate pre-1.0 requirement.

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
| `KitchenMemoryTests` | hosted unit tests |
| `KitchenMemoryUITests` | UI navigation tests |

The table lists native project targets. The pinned source package supplies
`KitchenKit`, the unhosted `KitchenKitTests` suite, its model and its DocC.
Xcode resolves the private [KitchenKit repository](https://github.com/ctwelve/KitchenKit)
as a remote Swift package. Make fixes in that repository and qualify the commit.
Update the project’s exact revision, regenerate `Package.resolved`, and update
the [dependency inventory](../DEPENDENCIES.md) together. The app and hosted tests
link the same product. [Source checks and unhosted tests](continuous-integration.md#private-kitchenkit-access)
use a separate workspace for that revision.

### Compiler boundaries

Use [ADR 0027](adr/0027-module-ownership.md) to decide when a module needs
its own compiler target across Kitchen Memory products.

Clients request one product and import KitchenKit. Two package-only targets
depend on neither the facade nor each other. KitchenEvidence implements causal
traversal and deterministic identity without access to Recipes or repositories.
KitchenDocuments accepts bytes and limits without knowledge of transport,
Recipe semantics or storage. Only the facade can turn its results into review
candidates. Keeping the built-in URL importer opt-in costs a client one
initializer argument. Moving retrieval alone to a public product would require
exposing discovery and normalization policy across that boundary. The app
enables retrieval. The companion omits it and can still publish and retry
supplied documents. The [client tour](https://github.com/ctwelve/KitchenKit/blob/main/KitchenKit.docc/KitchenKit.md)
describes which stores can atomically retain a delivery and its drafts.

Domain now owns the Recipe and selected Revision pair, placement values,
and Smart Folder errors. The compiler check builds Domain separately with
only its allowed dependencies. A full target trial exposed widespread
cross-module access to internal initializers and helpers. Operations and
persistence share transaction evidence and authority checks. Splitting them
now would widen access or require duplicate interfaces without removing those
dependencies. Revisit when a narrower transaction contract exists.

A local comparison on the same Mac used fresh, resolved SwiftPM scratch
directories, Debug, six jobs and the same inputs. Folding the two internal
targets back into the main target took 36.79 s clean and 1.02 s for an
unchanged rebuild. The split took 31.61 s and 0.66 s. These single samples
overlapped other developer work. They give no reliable speed advantage to
either layout. The split is worth keeping for the two enforced dependency
rules and the unchanged client import.

### KitchenKit responsibilities

KitchenKit keeps four responsibilities beneath `Interface/` and `Modules/`:

| Responsibility | Ownership |
| --- | --- |
| `Domain` | Values, identities, invariants, evidence projections |
| `Import` | Bounded webpage retrieval and deterministic Schema.org normalization |
| `Logic` | Product intentions, editing drafts, library, planning and Session operations |
| `Persistence` | Domain-facing repository interfaces, Core Data adapters, local stores, managed CloudKit |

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
captured-HTML/JSON-LD entry points. `Libraries/KitchenDocuments/` owns HTML
scanning and bounded JSON admission. `Modules/Import/` owns ordered candidate
discovery, Schema.org field and content normalization, and retained-output
accounting. These helpers share the same import limits. Exceeding a resource
ceiling invalidates the entire result. None performs network access or persistence.

### Application presentation taxonomy

Application Swift sources retain feature and responsibility homes inside the one
multiplatform `KitchenMemory` target:

```text
KitchenMemory/
├── KitchenMemoryApp.swift   native application entry point
├── Interface/              callable contracts, grouped by module
│   ├── Composition/        shared store refresh access
│   ├── CookingSession/     Session operations and local-store contracts
│   ├── CookingTimers/      timer storage and alert contracts
│   ├── Integrations/       action and search indexing contracts
│   ├── Planning/           Plan links, destinations and Start storage
│   ├── Settings/           preference capabilities
│   └── Samples/            bundled Recipe values and catalog entry points
├── Modules/
│   ├── Composition/        launch policy, runtime, shell and navigation
│   ├── RecipeLibrary/      browsing, editing, importing and scaling
│   ├── CookingSession/     active work, history, recovery and delivery
│   ├── CookingTimers/      countdowns, file acceptance and alert reconciliation
│   ├── Planning/           readiness, shopping and Session handoff
│   ├── SmartFolders/       saved searches and repair
│   ├── Integrations/       App Intents and Spotlight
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
| `ProductionTesting` | optimized release tests, non-distributable | off | release |

`ProductionTesting` is deliberately non-distributable. It retains production
compiler behavior while admitting disposable automated-test storage that is
disabled in the actual `Production` application. The saved `KitchenMemory`
scheme uses `Testing` for its default Test and Analyze actions, `Develop` for Run,
and `Production` for Profile and Archive. Its default plan runs hosted tests on both
native destinations and skips UI tests during feature development. The
`KitchenMemory Release` scheme runs UI tests in `ProductionTesting` using the
Cloud plan. The UI harness selects disposable storage through launch arguments.

KitchenKit is a dynamic Swift package product. Every project configuration sets
`MERGED_BINARY_TYPE = none`. The app embeds and signs the framework in its
standard Frameworks directory. The app and package each declare their direct
Collections dependency. Hosted tests link the same KitchenKit product and use
its public interface. SwiftPM resolves dependencies for the unhosted suite.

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
runtime creates `PreparedApp`, which retains the store and repositories,
Recipe Library and Session models, Planning, Smart Folders, timers, window
history, integrations and observers. Startup exposes prepared or unavailable
state with retry. Test hosts select explicit disposable storage.

`KitchenPreferencesStoring` owns application preference storage. Launch-time
cloud selection remains available before Kitchen preparation; composition binds
`OrganizationPreferencesStoring` only after resolving owner/store scope and
Kitchen identity. Settings and organization presentation share that observable
capability, including feature visibility, scoped expansion, and expansion reset.
[Personal iCloud](personal-icloud-synchronization.md#runtime-configuration)
defines which preferences can synchronize. Disposable graphs use in-memory
preferences.

`RecipeLibraryModel` crosses the deep `RecipeLibrary` seam for durable library
intentions. `RecipeDrafts` owns device-local Recipe Editing Draft membership,
contents, recovery, persistence, and frozen-command publication;
`FileRecipeEditingStore` owns atomic encoding and legacy restoration. The app's
`RecipeEditingModel` adapts bindings and discard presentation. Reset purges local
drafts before shared Kitchen contents. Recipe creation/editing is not a second
app-owned Save implementation.

[Simple editing](recipe-library-organization.md#simple-editing-in-the-recipe-pane)
covers native text identity, interpretation and responder lifetime.
[Structured draft history](recipe-draft-history.md) describes durable operations
on that same draft.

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

`CookingSessionPresentationModel` projects the separate `CookingSessions`
interface. [Session delivery](cooking-sessions.md#delivery-and-retry) owns the
ordered outbox and Entry draft effects. [UndoKit](undokit-integration.md)
coordinates eligible history with that delivery. Presentation owns selection,
dialogs, visits and optimistic projections.

Session controls observe the delivery queue, approved photos, publication,
in-flight work and the latest scoped history read. The registry supplies the
durable scene records, including unopened scenes. Delivery refreshes that read
on preparation, reload, recovery, owner and scene changes. A control may lag a
write in another window. Commands recheck the affected work before acting and
the history host repeats admission after suspension. An unreadable record
withholds delivery until recovery succeeds.

Views bind to projections and workflow values, localize typed failures, and own
transient presentation. They do not coordinate repository transactions or
reconstruct evidence. Container width selects Compact, Regular, or Wide Session
composition while stable snapshot row identities survive recomposition.

## Persistence

`CoreDataRecipeRepository`, `CoreDataCookingSessionRepository` and
`CoreDataPlannedCookRepository` are separate
main-actor adapters over the same container. Callers receive domain values and
classified evidence, never live managed objects. Each transaction uses its
actor-bound context; background work cannot move records between actors.

`CoreDataRecipeRepository` retains its public operations and isolated transaction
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

The store's current schema is `KitchenMemoryV1`. KitchenKit compiles the
[versioned Xcode model](https://github.com/ctwelve/KitchenKit/tree/main/Resources/Persistence/KitchenMemory.xcdatamodeld)
into `KitchenMemory.momd`. The app and both schema tools call
[`KitchenMemorySchema.loadModel()`](https://github.com/ctwelve/KitchenKit/blob/main/Interface/Persistence/KitchenMemorySchema.swift)
to load the package resource through `Bundle.module` and apply the marked UUID and binary
defaults. Those placeholders never establish valid evidence.

| Records | Identity and retention |
| --- | --- |
| Kitchen and ownership | Match the stable Kitchen ID and opaque owner before convergence. |
| Recipe payload, [authority](recipe-authority-v5-schema.md) and [images](recipe-media.md) | Revision IDs bind authored content and media. Save, Selection and disposition evidence govern currentness and pruning. |
| [Folders](folders.md), [Tags](tags.md) and [Smart Folders](recipe-library-organization.md#smart-folders) | Keep organization actions, checkpoints and batch receipts scoped by Kitchen and namespace. Smart Folder definitions have separate evidence. |
| [Planned Cooks](planned-cooks.md) | Operation IDs bind immutable envelopes to Plans. Retained references protect pinned Revisions. |
| [Sessions](cooking-session-v3-schema.md) and [photos](cooking-session-photos.md) | Preserve the Start snapshot, Facts, Closures and disposition evidence. Photo bytes may arrive separately. |

Scalar identifiers support lookup and reconciliation without relationships
or uniqueness constraints. Local fetch indexes and defaults are visible in
the [candidate inspection](personal-icloud-synchronization.md#development-schema-workflow).
The earlier V3 and V5 contracts describe evidence formats in the retired
SwiftData series. [ADR 0016](adr/0016-alpha-data-contract-and-beta-stabilization.md)
governs alpha compatibility.

`NSPersistentCloudKitContainer` mirrors the durable store when opted in.
The app consumes plain refresh and status signals. Ownership convergence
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
`KitchenKit/Tests/Support/`. The [CI contract](continuous-integration.md) owns
scheme/plan membership, destination requirements, and exact durable coverage.
