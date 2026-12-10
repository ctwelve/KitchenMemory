# Personal iCloud synchronization

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Kitchen Memory synchronizes one person's local recipe library between their
iPhone, iPad, and Mac through the private CloudKit database. Local Core Data
storage remains authoritative while offline; CloudKit transports changes when
the person's iCloud account and network are available.

This describes the current private transport. [ADR 0026](adr/0026-kitchen-sharing-before-1-0.md)
requires separate multi-person access, permission enforcement and a signed
two-account exercise in KitchenKit before 1.0. Personal sync provides no
evidence of participation. A complete sharing interface can follow later.

## Architectural boundary

[KitchenKit repositories](implementation-architecture.md#persistence) share
one configured `NSPersistentCloudKitContainer`. `Kitchen.ID` identifies the Kitchen across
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
home. The app opens the same `KitchenMemory.sqlite` on each clean launch.
The new preference takes effect then. Local-only mode omits CloudKit options.
Personal sync selects the private database. Both modes enable persistent
history tracking and remote-change notifications. In-memory and explicitly
located stores are local-only. Reopening a store can show retained history.
Only a signed multi-device exercise can establish export after reconnection.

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

Core Data mirroring requires persisted attributes to be
optional or have schema defaults and does not support unique constraints. The
model defaults exist solely so CloudKit can instantiate records; domain
initializers still supply every meaningful value, and repository reconstruction
must never treat a schema placeholder as trusted product data.

Offline devices can create separate rows with one logical UUID. Repositories
coalesce exact duplicates and classify missing or contradictory evidence.
[Recipe authority](recipe-authority-v5-schema.md) derives currentness from
Save and Selection evidence. [Recipe restoration](recipe-disposition.md) and
[Session restoration](cooking-sessions.md#history-deletion-and-later-use)
resolve observed deletions only. [Maintenance](records-maintenance.md) owns
retention and pruning.

Preserve deployed CloudKit record types and fields. Add new types and fields
without renaming or repurposing published ones. Compare the
[schema inventory](implementation-architecture.md#persistence) with actual
deployed definitions before freezing a candidate.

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

## Store compatibility

Xcode selects the current Core Data model version. Store metadata determines
structural compatibility. Never infer it by scanning Recipe content.
[ADR 0016](adr/0016-alpha-data-contract-and-beta-stabilization.md) permits
alpha store recreation without promising a SwiftData migration. Preserve
current-model evidence and pending work through ordinary failures. The beta
reset requires separate review, notice and evidence.

## Development schema workflow

Build the signed [acceptance harness](../Tools/SessionCloudKitAcceptance/README.md)
and [administrator](../Tools/CloudKitProductionSchemaAdmin/README.md) from
the same candidate. Run each tool's read-only `schema` command before any
initialization. Compare the loaded version, entities, attributes, defaults,
relationships and fetch indexes with the app model. Include Recipe claims,
components and alternatives, Plans, Smart Folders and Session photo payloads.
Stop on a stale build, missing model or mismatch.

Local inspection cannot establish deployed compatibility. Review record types,
field types, server indexes and roles in CloudKit Console. Record unknowns as
unverified and refer incompatibilities for an explicit release decision.
[Earlier deployments](history.md#cloudkit-deployments) supply comparisons only.

For an authorized Development exercise:

1. Build and sign the `KitchenMemory` scheme with the `Develop` configuration
   for My Mac. Its distinct app identifier gives the Development store its own sandbox,
   while its entitlements select the separate
   `iCloud.net.ctwelve.dev.KitchenMemory` container.
2. Launch that Mac app once with `--initialize-cloudkit-schema`.
3. Inspect record types, indexes, and security roles in CloudKit Console.
4. Exercise create, edit, delete, offline, reconnect, and concurrent-edit paths
   on at least two devices using the same development iCloud account.
5. Record the candidate, environments, devices, observations and omissions.
   Stop before any Production-container operation.

The Mac Develop initializer opens the current private store, initializes the
schema and unloads the store. iOS and other configurations omit the switch.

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

## 1.0 validation boundary

Automated tests prove local repository behavior, CloudKit configuration
selection, deterministic Kitchen bootstrap, and remote-change refresh wiring.
Apple's service itself still requires device-level integration exercises:

- changes made on iPhone appear on iPad and Mac;
- local reading and editing work while offline and converge after reconnect;
- deletes and concurrent edits settle without corrupting revision ownership;
- Plan changes, Smart Folder definitions and Session photo bytes converge
  after offline edits and reconnection on two devices under one account;
- sample installation remains idempotent across devices; and
- signed release-like builds report understandable account or sync failures.

Those exercises are release evidence, not substitutes for deterministic
business-logic tests.
