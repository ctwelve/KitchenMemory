# Personal iCloud synchronization

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Kitchen Memory synchronizes one person's local recipe library between their
iPhone, iPad, and Mac through the private CloudKit database. Local SwiftData
storage remains authoritative while offline; CloudKit transports changes when
the person's iCloud account and network are available.

This is deliberately narrower than a shared Kitchen. Multi-person membership,
invitations, permissions, attribution, and shared-database ownership remain a
post-1.0 product slice. The first integration must not erase those concepts or
make them SwiftData concerns.

## Architectural boundary

[KitchenKit repositories](implementation-architecture.md#persistence) share
one configured SwiftData container. `Kitchen.ID` identifies the Kitchen across
devices. CloudKit record names, database scope and arrival order never decide
domain identity or currentness. Fresh personal stores use a deterministic
Kitchen identity and validate its [owner](#kitchen-ownership) separately.

## Runtime configuration

`Develop` launches use the private database in
`iCloud.net.ctwelve.dev.KitchenMemory`; `Production` uses
`iCloud.net.ctwelve.KitchenMemory`. They select the Development and Production
CloudKit environments respectively. The multiplatform `KitchenMemory` target
selects separate iOS and macOS entitlement files while retaining those
environment-specific containers. SDK-qualified settings select separate iOS
and macOS property lists, so the iOS remote-notification background declaration
is not carried into the Mac product. `Debug`, `Testing`, and the non-distributable
`ProductionTesting` configurations use explicit local or in-memory stores and
never require an iCloud account.

Develop and Production enable personal synchronization by default.
Settings lets a person opt this device out. The shared application
preferences store gives that key device-local scope rather than iCloud scope:
disabling sync on a travel Mac must not silently disable it on an iPhone at
home. The same named durable store changes between SwiftData's explicit
`.private` and `.none` CloudKit configurations; recipe content never moves into
an alternate store. Because a `ModelContainer` selects its CloudKit database
when constructed, a change is recorded immediately but takes effect on the next
clean app launch.

SwiftData history remains in that durable store during local-only launches; a
repository test reopens the store and verifies those transactions are still
available for reconnection. The signed multi-device acceptance exercise remains
the authority for confirming that managed CloudKit exports that retained work.

Two preferences can travel through `NSUbiquitousKeyValueStore` when personal
preference sync is enabled. They are the [sample onboarding answer](sample-pack.md)
and the [Safari import destination](web-import.md#safari-button-capability-milestone).
An iCloud account change clears the prior choices. A delayed answer cannot
authorize reinstalling samples. An established Kitchen suppresses first-run
onboarding independently of preference delivery.

[Session delivery and reading state](cooking-sessions.md#delivery-and-retry),
staged photos, timers, pending Plan Starts, Recipe drafts and Undo history stay
on the device. Accepted evidence travels through the managed store.

Managed imports trigger a persistent-store change notification. The app
reconciles ownership before refreshing projections from retained evidence.
The Session repository refreshes its read context so cached records cannot
hide a new deletion or restoration. A notification neither identifies every
arriving Fact nor proves that all devices have synchronized.

Settings reports the current iCloud account availability and the public managed
CloudKit setup, import, and export event state. It never equates “account
available” with “every record has synchronized”: an in-progress event says
syncing, a completed error says attention is required, and a successful event
returns to available. Account-change notifications trigger a fresh check.

Re-enabling synchronization after a local-only launch is a reconnection, not a
simple inverse toggle. The app requires explicit confirmation before recording
that choice and explains that this device's recipes and revision history will
merge with the iCloud copy on the next launch. Managed CloudKit then imports and
exports changes accumulated while the copies were disconnected. The person is
asked to review the combined library after sync completes rather than treating
either copy as an unquestionable backup.

## Schema rules

SwiftData's managed CloudKit integration requires persisted attributes to be
optional or have schema defaults and does not support unique constraints. The
V1 record defaults exist solely so CloudKit can instantiate records; domain
initializers still supply every meaningful value, and repository reconstruction
must never treat a schema placeholder as trusted product data.

Offline devices can create separate rows with one logical UUID. Repositories
coalesce exact duplicates and classify missing or contradictory evidence.
[Recipe authority](recipe-authority-v5-schema.md) derives currentness from
Save and Selection evidence. [Recipe restoration](recipe-disposition.md) and
[Session restoration](cooking-sessions.md#history-deletion-and-later-use)
resolve observed deletions only. [Maintenance](records-maintenance.md) owns
retention and pruning.

After the first production schema is deployed:

- never remove, rename, or repurpose a published record type or field;
- add a new immutable SwiftData schema version and tested migration for local
  changes;
- add CloudKit record types and fields additively; and
- validate older app versions and offline data before promotion.

The [schema inventory](implementation-architecture.md#persistence) distinguishes
the current model from historical record families. An alpha store may need
recreation under [ADR 0016](adr/0016-alpha-data-contract-and-beta-stabilization.md).

## Kitchen ownership

`KitchenOwnershipRecord` carries an opaque owner identifier for the selected
container. Startup and store refresh can claim eligible unowned legacy alpha
Kitchens for that owner. An explicitly different owner stops convergence
without mutation. This rule does not transfer a Kitchen between accounts.

A confirmed sign-out or different account revokes offline eligibility for
the rejected owner across relaunches. A temporary network failure still
permits offline use for an eligible cached owner. [Spotlight](web-import.md#shortcuts-and-spotlight)
requires current verification even when offline reading is available.

A native lock covers the rejected owner's Library,
Import, and Settings windows and their sheets. The lock keeps their editors,
pending work, and navigation mounted. Authoring commands and automatic retry
pause while the lock is visible. **Try Again** checks the owner of the existing
Kitchen and restores access after that owner is verified. If the app discovers
the conflict during startup, the startup recovery screen handles the check.
Dispatched history operations wait before preparing or accepting new effects;
already accepted receipts remain available for exact recovery. Timer announcements
also wait without consuming elapsed timers. A native import response whose owner
validation expired leaves its URL available for a deliberate retry.

## Migration authority

Kitchen Memory does not infer whether a migration ran by repeatedly examining
recipe content. SwiftData structural changes are declared through immutable
`VersionedSchema` types and `KitchenMemoryMigrationPlan`; the persistent store's
schema metadata is the authority for which structural stages remain.

Future data rewrites that do not change the SwiftData schema need an equally
explicit, durable migration ledger. They must not become content probes that
scan a person's Kitchen on every launch, and they must not rely on private Core
Data metadata.

## Development schema workflow

Schema administration is an explicit development operation, not application
startup behavior.

1. Build and sign the `KitchenMemory` scheme with the `Develop` configuration
   for My Mac. Its distinct app identifier gives the Development store its own sandbox,
   while its entitlements select the separate
   `iCloud.net.ctwelve.dev.KitchenMemory` container.
2. Launch that Mac app once with `--initialize-cloudkit-schema`.
3. Inspect record types, indexes, and security roles in CloudKit Console.
4. Exercise create, edit, delete, offline, reconnect, and concurrent-edit paths
   on at least two devices using the same development iCloud account.
5. Reset the development environment only when a deliberate pre-release
   incompatible correction is authorized.
6. Stop after validating the development container. Production promotion is a
   separate, deliberate release operation in the production container as
   described below; deploying the development container does not advance it.

The Mac Develop initializer uses `NSPersistentCloudKitContainer` with the
[current model](implementation-architecture.md#persistence), unloads the
store and lets SwiftData open it. iOS and other configurations omit the switch.

Production schema deployment is one-way in practical terms. It must never be a
routine build step, CI action, or automatic launch task.

Development and Production intentionally use different CloudKit containers as
well as different app identifiers. Before a release schema is promoted, its
additive definition must be initialized and reviewed in the production
container's Development environment, then deliberately deployed to that
container's Production environment. The ordinary Development app never receives
the production container entitlement.

No shared scheme performs that production-container administration. The
separately reviewed, Mac-only tool in `Tools/CloudKitProductionSchemaAdmin`
initializes its selected model only in the Production container's Development
environment. It is absent from the Xcode project, schemes, plans, archives, and
product binaries; uses a disposable store; and cannot deploy Production. The
project checker rejects either schema harness if its name enters the project.
CloudKit Console remains the deliberate Production deployment surface.

The administrator selects V7. It omits Planned Cooks, Smart Folders and
Session photo payloads. Shared Recipe record classes have also changed since
the original V7 build. Before promotion, qualify the administrator against
the exact candidate, review fields and indexes, and verify two-device
convergence in Development. [Earlier deployments](history.md#cloudkit-deployments)
provide historical comparisons only.

## 1.0 validation boundary

Automated tests prove local repository behavior, CloudKit configuration
selection, deterministic Kitchen bootstrap, and remote-change refresh wiring.
Apple's service itself still requires device-level integration exercises:

- changes made on iPhone appear on iPad and Mac;
- local reading and editing work while offline and converge after reconnect;
- deletes and concurrent edits settle without corrupting revision ownership;
- sample installation remains idempotent across devices; and
- signed release-like builds report understandable account or sync failures.

Those exercises are release evidence, not substitutes for deterministic
business-logic tests.
