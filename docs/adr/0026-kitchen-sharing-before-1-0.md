# ADR 0026: Require working Kitchen sharing in KitchenKit before 1.0

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted release requirement, implementation and acceptance pending
- Date: 2026-12-10
- Delivery: [#348](https://github.com/ctwelve/KitchenMemory/issues/348)

A future host must be able to share a Kitchen without inventing rules for
membership, permissions or conflicting edits. Move the sharing mechanism
and its two-account proof into the 1.0 requirements. This amends the timing
in [ADR 0004](0004-apple-persistence-and-portability.md). The full invitation
and membership interface can follow separately.

## What KitchenKit must enforce

The Kitchen is the scope of collaboration. Participation grants specific
rights to that Kitchen and never transfers the Kitchen Owner's identity.
Keep a participant's personal Kitchen separate. A matching identifier, a
cached selection or a locally present record cannot establish permission.
The [personal synchronization](../personal-icloud-synchronization.md)
contract continues to apply to the owner's private data.

Support establishing and accepting participation, resolving current access,
changing permissions and ending access through a host. Check scope and
permission when reading or accepting work, including retry after suspension,
account changes and reconnection. Distinguish a temporary inability to
verify access from confirmed revocation. A disconnected device cannot know
about a change it has yet to receive. Define offline eligibility explicitly,
revalidate before publishing queued work and prevent further disclosure or
replay when access is withdrawn. Keep rejected local work isolated from other people and Kitchens.

Preserve attribution, stable identities, immutable Recipe and Session
evidence, and the distinction between missing and contradictory evidence.
Define what travels with a Kitchen, including referenced media, deletion
and retention. Keep drafts, pending work, native Undo history and timers
device-local. An ordinary member edit must never authorize an owner-only
operation or affect another Kitchen.

## Release evidence

Use [the transport investigation](https://github.com/ctwelve/KitchenMemory/issues/200)
to compare managed and direct CloudKit support. Keep record layout,
share topology, permission representation and transport open until tested.
Require a working implementation through the ordinary KitchenKit interface
and a signed Development exercise with two distinct accounts and disposable
content. Demonstrate participation, allowed and denied operations, new
evidence in both directions, offline conflict and retry, permission changes,
revocation and isolation across relaunch. Repeat the personal-sync checks.

A design, mock transport or two devices signed into the same account cannot
establish this result. A minimal host can provide the required system
interactions. Product collaboration screens, comments, reactions and live
joint cooking are outside this gate. Production deployment and release
remain subject to [separate approval](0020-scale-release-assurance-to-scope.md).
