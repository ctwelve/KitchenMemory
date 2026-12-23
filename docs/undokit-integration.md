# UndoKit integration

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

[ADR 0022](adr/0022-shared-durable-undo-framework.md) owns history policy.
`RecipeOrganizationHistory` opens one device-local UndoKit session for the
initiating logical window, scoped by Kitchen Owner, store and Kitchen. The
100-group limit bounds actionable history, not disk usage. Focused text controls
keep native Undo priority. [App-wide acceptance](https://github.com/ctwelve/KitchenMemory/issues/204)
remains separate from [consumer qualification](history.md#completed-feature-checks).

## Operations on the shared timeline

| Operation | Eligibility and recovery |
| --- | --- |
| Folder moves and Tag assignments | [Atomic batches](#atomic-folder-selections-238) and [observed assignments](#tag-assignments-239) |
| Recipe publication and disposition | [Existing Recipe Save](recipe-reconciliation.md#ordinary-existing-recipe-save), [Delete and Restore](recipe-disposition.md#scene-history), [component merge](recipe-disposition.md#merge-before-deleting-a-component) |
| Recipe Editing Draft | [Structured edits](recipe-draft-history.md) and [photo history](recipe-media.md#structured-photo-history) |
| Smart Folder | [Definition changes and repair](recipe-library-organization.md#smart-folders) |
| Planned Cook | [Readiness, shopping and Plan history](planned-cooks.md#undo-and-redo) |
| Cooking Session | [Active work](cooking-sessions.md#active-session-undo), [photos](cooking-session-photos.md#undo-and-retention) and [visibility](#session-visibility-287) |

Drafts, Planning and Smart Folders register separate typed operations and
pending files in the same session. For the shared Recipe and Session codec,
[`RecipeOrganizationHistoryChange`](https://github.com/ctwelve/KitchenKit/blob/main/Interface/Persistence/RecipeOrganizationHistoryRepository.swift)
reads the original single Folder shape and the following explicit versions.

| Version | Change |
| --- | --- |
| 2–3 | Folder batch, Tag membership |
| 4–6 | Session progress, scale, Outcome |
| 7–8 | Session disposition, Entry |
| 9–11 | Recipe authority, Session photo, component merge |

Unknown versions and unreadable pending work block recovery. Never replace
them with empty history.

## Saved Recipe placement

A move to a Folder or Unfiled records only changed placements. A no-op
creates no group or receipt.

KitchenKit owns the typed change, eligibility checks and compensation through
`RecipeOrganizationHistory` and `RecipeOrganizationHistoryRepository`. The
Core Data adapter checks current Recipe, Folder and causal evidence inside the
same transaction that accepts the assignment and its complete-token receipt.
An exact retained receipt resolves an already accepted outcome before checking
later interference; recovery does not replay an accepted action.

### Persistence compatibility

KitchenKit opens scene history with [UndoKit 1.1.x](../DEPENDENCIES.md#undokit-integration).
An empty Undo or Redo returns `.noChange` and leaves the scene available.
Only an accepted command proves a domain change.

On `migrationRequired`, KitchenKit closes the V1 session and calls
`HistoryStore.migrate` with the same working identity and a separate
`History.sqlite.v2.sqlite` destination. UndoKit retains the original files in
`History.sqlite.retired`. Keep that directory intact. The migration affects
only the device-local history database. The Kitchen store, domain receipts,
pending delivery files and draft media stay in place.

After the converted session opens and KitchenKit checks eligibility, an atomic
`History.sqlite.v2-active` marker binds that scene to the replacement. If the
handoff stops before then, the next open retries the same paths and UndoKit
checks the destination’s provenance. A missing active store, conflicting
marker or unrelated destination blocks use. Never create a fresh timeline
over retained evidence. New scenes create current-format history directly.

The shared organization records
carry two additive versioned namespaces: `organization-history-receipts-v1` and
`organization-history-recoveries-v1`. Their version-1 payloads contain the full
frozen delivery and outcome witness. The existing `organization-batches`
`BatchReceipt` format and ordinary organization pending-command format remain
unchanged. No existing schema declaration or receipt payload is repurposed.

Each local UndoKit history database has a separate
`History.sqlite.organization-pending.json` sidecar. Its version-1 envelope freezes
the scope, token, member, command, effect and inverse intent before host delivery;
it also retains a proved terminal inverse rejection. Retry uses that exact
frozen delivery. Missing receipts remain unresolved unless rejection is durably
proved. Recovering a rejected compensation uses the separate recovery receipt
namespace and retires actionable history instead of inventing Redo. Explicitly
discarding a proved rejected compensation retains current domain organization.
These local history files do not replace the authoritative Core Data receipts.

### Scope and invalidation

The app registry retains local history under Application Support's
`RecipeOrganizationHistory`, scoped by owner, store, Kitchen and initiating logical
scene. Scene disconnection closes presentation without disposing eligible history;
explicit disposal writes a durable marker. Owner/store/Kitchen changes and reset
retire the prior generation, with an invalidation-intent marker blocking restoration
if the generation write fails.

Eligibility uses Recipe membership/deletion/restoration evidence and relevant
source/target Folder evidence. Interference conservatively clears the initiating
scope's actionable history when any retained anchor is ineligible; it does not
attempt to salvage unrelated groups within that scope. Domain acceptance repeats
the checks even if the presentation previously reported Undo available.

## Atomic Folder selections: #238

[#238](https://github.com/ctwelve/KitchenMemory/issues/238) routes selected Recipe
moves and multi-Recipe drops through the same scene owner. One accepted action
contains the sorted changed-member set, including each Recipe's original Folder
or Unfiled placement. Unchanged members do not enter the group. Every member's
eligibility is checked before one organization transaction accepts the complete
batch and receipt; a stale member refuses the entire compensation.

Before and after evidence advances each affected member on the shared timeline.
Native action names use the changed-member count. Remote delivery can arrive
incrementally even though local acceptance is atomic.

## Tag assignments: #239

[#239](https://github.com/ctwelve/KitchenMemory/issues/239) uses the same initiating
scene timeline for Add Tag and Remove Tag on one saved Recipe or a selection.
Only changed members enter one atomic group. Add excludes existing membership;
Remove freezes each observed assignment identity. Undo/Redo append fresh accepted
compensation instead of reviving removed dots. Receipts retain the lineage from
each logical assignment to its fresh replacements, so Undo of an older Add can
follow its own replacement after Undo Remove without claiming other assignments.
Known relevant external evidence, unavailable Recipes and changed/merged/deleted
Tags refuse the entire group. A frozen removal never absorbs later assignments.

Receipt lookup precedes eligibility, including after accepted reply loss.
Exact retry retains the original command identity.
Tag creation, rename, merge and deletion remain outside undo eligibility.

## Active Session progress: #277

Progress retains the Session, exact target states and expected immutable
evidence. The version-1 pending envelope and receipt can carry the frozen
Session Fact identity, time and causal heads.

The existing ordered Session delivery owner admits progress only after its FIFO
settles. The history sidecar freezes the progress delivery before domain writes;
it is the recovery owner for that history operation, rather than a second copy
of the intention in UserDefaults. Pending history prevents later Session work
from overtaking it. Registry startup and delivery inspect durable sidecars for
unopened and disconnected scenes; unreadable evidence remains a delivery barrier.
A late native callback checks admission before freezing a new compensation, so
it cannot deadlock the earlier ordinary retry owner. Normal Entry delivery retains its original acceptance and
newer-draft rules. Native history availability also consults unresolved Session
work; final delivery repeats this admission check.

Within one Core Data transaction, acceptance checks owner/Kitchen scope, Active
lifecycle, ordinary disposition, target validity, exact prior progress, and the
expected Session evidence. It appends the Fact and complete-token receipt
together. Receipt lookup precedes eligibility, so an accepted reply loss can be
resolved after later lifecycle changes without replay. Only eligible same-scene receipts
advance the expected evidence for an earlier inverse.

A Session boundary retires the whole affected scene generation, even when the
next native callback addresses an interleaved Folder or Tag. Reconciliation
removes eligible history details through UndoKit's generation retirement;
uncertain or rejected compensation retains its exact pending evidence until
settled or explicitly discarded. Neither retirement nor failed compensation
creates Redo or deletes domain Facts. Native compensation refreshes Session
presentation without invoking command navigation or reading advancement.

## Active Session working scale and Outcome

Scale and Outcome use the same ordered admission, atomic Fact and receipt,
and recovery path as progress. Scale compensation restores the exact prior
working yield, quantities and ingredient choices. Outcome compensation restores
the prior assessment, including none. Unchanged choices preserve Redo.
[Active Session Undo](cooking-sessions.md#active-session-undo) owns the
eligibility and conflict rules.

## Session visibility: #287

The visibility change carries visibility, observed deletion consent and the
disposition phase. The ordered Session delivery owner will not overtake an
earlier ordinary command, unresolved receipt, or in-flight compensation.
An accepted ordinary disposition receipt retires its previous scene generation
even when that generation contains only Folder and Tag actions. Before clearing
the old generation, a local boundary marker retains the authoritative receipt.
Adoption in the new generation does not append a second deletion or restoration.
Reopen checks the exact receipt and whether it has already been adopted. Unreadable
recovery evidence blocks further delivery.

Undo and Redo append evidence under an eligible fresh identity. Undo Delete
restores only its captured deletion and Undo Restore makes a fresh deletion for
the reverse direction to observe. Visibility never rewinds cooking evidence,
lifecycle or lineage, and retained history cannot recover pruned identity.

## Ordinary Active Session Entries: #294 and #295

The Entry change includes the stable Entry ID and exact before/after value.
A frozen regular or compensating publication retains its Fact identity, causal
heads and exact encoded payload. Withdrawal restoration additionally checks the
accepted withdrawal in the same generation. Normal Revise still cannot edit a
withdrawn Entry. Conflict resolution is not ordinary reversible revision. The
existing Session V3 revision Fact expresses restoration without changing the
Session store schema. Scope, pending delivery and receipt-first rules are the same
as for other Active Session Facts.

The ordinary submission's local presentation marker identifies which draft may
be cleared after proof of the exact accepted Fact. It is not another delivery
queue. Inverses never consume, retarget or clear a newer draft. A dirty inline
editor withholds the next app inverse for its Entry only. The app does not skip
to older actions, and focused native text keeps its Undo priority.

## Public integration contract

Declare one `HistoryOperation` per host family with versioned command/effect
codecs and a canonical sorted-key fingerprint. Retain its exact registration and
`HistorySessions` owner. Submit through the session's typed `HistoryCommands`;
do not recreate lookalike registrations per action. Persist complete
`HistoryToken` identity and member effects with domain acceptance. Outcome lookup
reloads authoritative receipts without repeating the action. In production, a missing
receipt alone cannot prove rejection.

Native callbacks synchronously admit requests through the supplied UndoManager
facade. Domain work and finalization complete asynchronously; await
`waitForNativeOperations()` before observing completed state. Do not register
another reciprocal callback or claim the semantic inverse finishes inside the
native callback. AppKit/UIKit bindings preserve focused local text priority,
including refusal to fall through from an empty local stack to an older app action.

Install `session.setNativeActionNameResolver(_:)` to map retained host presentation
metadata to localized action names. Reinstall it after reopening or a language
change. The framework owns native label refresh; hosts retain meaning and
localization. The synthetic test stores an action identifier, resolves it to an
English label, then reopens with a French resolver without changing domain values.

Kitchen Memory supplies `HistoryOwnerAdmission` to every typed history family.
An observed owner rejection suspends preparation and authority delivery, including
work already handed to UndoKit. Direct proof of the same owner wakes that work
independently of window opening or the draft queue. Scene disposal and reset
cancel the affected native waits. Exact accepted receipts remain readable while
locked; explicit recovery of a previously frozen Session delivery retains its
existing disposal rules and does not revive Undo. Queued gestures remain at the
head through asynchronous history opening and resume before later Undo or Save.

## Testing-only qualification

The [package inventory](../DEPENDENCIES.md#undokit-integration) owns linkage.
The `TESTING` host accepts `--ui-testing --undo-qualification <UUID>` and
stores synthetic collection values and receipts under
`Application Support/UndoQualification/<UUID>`. The UUID cannot select a
Kitchen database or an arbitrary path. The harness replaces one JSON file
containing values and full-token receipts. Its exclusive single-writer
assumptions do not extend to production repositories.

### Executable proofs

The native application plan includes:

- `UndoKitQualificationTests`: typed ordered identities, native Undo/Redo and
  reopening without replay, with host-resolved native action names.
- `UndoKitRecoveryQualificationTests`: accepted reply loss, durable authoritative
  recovery, unresolved outcomes remaining blocked, synchronous native admission
  before suspended host completion, and durable inverse rejection without false
  Redo or fallback to an older action.
- `UndoKitBoundaryQualificationTests`: all-or-nothing batch rejection, proved
  pre-write host failure, 100-group retention/depth, generation disposal and
  unreadable-store refusal without replacement, including attempts to reopen a
  retained store with a mismatched working identity or unknown scope.
- `UndoKitNativeRoutingTests`: local text priority, empty-local-stack isolation,
  independent windows and restored/disposed presentation history.
- `UndoKitRelaunchTests`: actual application termination/relaunch after finalized
  acceptance and after unacknowledged host acceptance, with duplicate-free recovery.

Run these through [Xcode's Test action](agents/xcode.md). The app/UI tests use
signed native hosts. Their synthetic control names are explicit localization
contract exceptions, compiled out of distributed builds; they are not the
shipping localized action-name proof.

### Short native walkthrough

Use the Testing app's qualification screen with the same disposable UUID across
relaunches (`--ui-testing --undo-qualification <UUID>`):

1. Apply once: the state becomes `Bread, Soup; accepted: 1`.
2. Focus **Collection history**. On Mac use Edit > Undo and Edit > Redo; on
   iPhone use the system three-finger Undo/Redo gestures. Undo restores
   `Soup, Bread; accepted: 2`; Redo returns `Bread, Soup; accepted: 3`.
3. Relaunch with the same UUID. The values and available history survive; a
   relaunch alone must not increment the accepted count.
4. With VoiceOver, reach and activate Apply/Undo/Redo and read the state. Check
   that names, availability and focus make the action and result understandable.
5. Select **Remove test files** when finished. Record platform, observations and
   any refusal or unexpected focus change with the candidate results.

The [October qualification record](history.md#completed-feature-checks)
retains results, limitations and the agreed recovery scope.
