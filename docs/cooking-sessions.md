# Cooking Sessions

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

A Recipe Revision describes maintained intent. A Cooking Session records one
performance of that Revision. It can move among one person's devices without
making any device the owner of the cook.

See the [interface](cooking-session-interface.md) for reading, progress and
Finish, the [V3 contract](cooking-session-v3-schema.md) for the original
evidence format, and [Session photos](cooking-session-photos.md) for attachment
commitments and payloads.

## Start and historical context

Viewing a Recipe never creates a Session. Explicit Start mints one stable
Session identity and succeeds only after one sufficient, immutable Execution
Snapshot is locally durable.

The snapshot is self-contained cooking context: authored Recipe content,
working yield and structured quantities, targetable Session-owned ingredient
and instruction identities, lightweight provenance, and optional media
references. Recipe and Recipe Revision identities explain where it came from;
the source objects are not runtime dependencies.

A sparse or imperfect Recipe may still produce a sufficient snapshot. Missing
required envelope material does not produce a partial user-visible Session.

When a Recipe uses pinned components, ordinary Start and Planned Cook handoff
resolve the same bounded graph before accepting any Session root. Each
occurrence retains its pinned Recipe and Revision provenance, authored
requirement, exact root-relative multiplier and separate ingredient and
instruction groups. Using a component twice never shares its progress or
alternative-choice targets. User-visible headings and row order follow the
authored placements. Missing required content leaves the parent Recipe
readable but does not create a partial Session or a link from a Planned Cook.
An unchanged Start can retry after the missing content arrives.

The captured multiplier applies to authored numeric quantities, not package
sizes, units, equipment, instructions, temperatures, timings or free text.
It combines with each Session working scale without rewriting source amounts.
Fixed, manually reviewed and text-only quantities remain as written. Where
authored yields are incomparable, both Start routes use the same explicit
multiplier chooser for each unresolved occurrence. Choices apply only to this
cook and do not modify the Recipe. The frozen retry retains exact choices and
rejects changed identities. Planned Start also freezes the selected Recipe
Revision, yield and ingredient options, so a Plan change before acceptance
requires new consent. A subsequent Recipe edit, deletion or pruning does not
change the captured preparation or its descendants.

## Lifecycle

A Session has three lifecycle states.

- **Active** accepts progress, working amounts and ingredient choices,
  Entries, photos and Outcome changes.
- **Stopped** is deliberately dormant and resumable. It accepts no cooking
  activity until explicit Resume.
- **Finished** is an immutable closure created only after careful user
  confirmation.

Only durable user actions change lifecycle. Sleep, process termination,
navigation, network loss, inactivity, or another device appearing never Stops,
Resumes, or Finishes a Session.

Finish may occur from Active or Stopped. Finished never reopens or accepts
further evidence. Further cooking begins through Session Continuation: a new
Active Session with its own identities, a self-contained inherited baseline,
and explicit lineage to the Finished source.

Several Sessions may be Active at once. Presentation may recommend one current
Session locally, but devices, clocks, and view state are never lifecycle
authority.

## Delivery and retry

`CookingSessionDelivery` stages ordinary commands in an ordered local outbox.
Retries reuse the original Session, Fact or Closure identity.
[Undoable operations](undokit-integration.md#active-session-progress-277) coordinate with
that queue and freeze delivery in their own journal. A command definitively
rejected because the Session already Finished retires without losing local
Entry text. Uncertain outcomes remain pending.

The current Session, Entry drafts, pending commands and waiting Starts,
history publication, visits, and reading preferences share one device-local
namespace per Kitchen Owner, store, and Kitchen. Relaunch and local reset use
that same scope. Earlier unscoped values remain in place for manual recovery
after their original ownership is established.

Delivery distinguishes domain acceptance, terminal retirement without acceptance,
pending failure, and a Start waiting for unavailable pinned components. Logic
checks for a retained root before component prerequisites. A Start that reaches
the component wait stops before a root write and leaves the FIFO, so other Sessions
can still accept work. The wait keeps the exact identity, revision, time, and
multipliers. The cook can try again from the alert or choose Start on that same
Recipe Revision. Not Now dismisses the alert and keeps the waiting Start. Cancel
withdraws it. Launch and external refresh leave it available for explicit retry.

Stale restore or closure consent retires and requires a new explicit choice;
an already completed restore retires idempotently. An empty queue does not
authorize a composite Submit-and-Finish action. Accepted Entry clearing and
continuation target mapping cross the existing local storage seam before retirement,
independently of later navigation success. Launch, external refresh, and explicit
retry all use the same path for queued delivery.

The store persists the FIFO and waiting Starts together, including when a Start
moves between them. It accepts the existing command-array and single-command
encodings. Reset clears both states. Durability and corrupt-storage handling
follow the existing UserDefaults policy.

## Cooking interaction

The [reader](cooking-session-interface.md#reading-and-progress) uses the
immutable snapshot and Session projection. Progress records resulting states.
An ingredient is open or accounted for. Each instruction can be completed,
skipped or reopened. Changing emphasis alone records no progress. A conflict
keeps the affected row visible. Scaling recalculates from the original snapshot.
[Display conversion](measurement-conversion.md) and [timers](cooking-session-timers.md)
stay local to the device.

## Session Entries and Outcome

A Session Entry is exact user-authored text, optionally anchored to one
Session-owned ingredient or instruction identity. It does not carry a deviation
enum, reason, input-modality marker, inferred structure, or automatic Recipe
meaning.

Entries may be causally revised, retargeted, or withdrawn without deleting
earlier evidence. A local meaningful draft survives navigation, Stop, and
process relaunch. Finish and remote Finish must offer explicit handling for that
draft; no path silently loses or misassigns it.

A submission retains its exact text, target and identity until local
acceptance. Retry never clears newer edits. The [composer and Finish rules](cooking-session-interface.md#notes-and-outcome)
cover explicit submission, copy, discard and Continuation.

Session Outcome is optional and distinct from lifecycle. Its coarse values
are great, okay and unsuccessful. Finishing without Entries or Outcome makes
no claim about whether the cook followed the Recipe.

## Active Session Undo

Ingredient and instruction progress, committed working-scale changes,
ingredient choices, optional Outcome, ordinary Entry edits and
[photo actions](cooking-session-photos.md#undo-and-retention) share the
initiating scene's Undo timeline. Each deliberate changed state earns one
group after acceptance. Undo restores the exact previous resulting state,
including Skipped, by appending a fresh compensating Fact; Redo does likewise.
Exact retries retain the same frozen Fact identity, time, and causal frontier.
No-op choices earn no group. Working-scale Undo restores the complete prior
yield, exact factor and ingredient quantities; it never compounds inverse
arithmetic. Presets, basis selections and custom-factor Apply commit separately;
intermediate custom-factor edits do not. Outcome Undo restores the exact prior
assessment, including none; setting or clearing an unchanged value earns no group.
Conflict resolution remains on its ordinary non-undo path because there is no
unambiguous prior value. Focused native text retains responder priority.

Undo Submit withdraws the original Entry. Redo Submit and Undo Withdraw restore
that same Entry with a fresh revision Fact, preserving the Entry ID and exact
authored text and target. Repeated identical submissions are separate Entries.
Revision and retargeting restore their exact prior and resulting values. A Save
changing text and target is one action. A Save that changes neither leaves Redo
available. Unsaved changes in an inline editor temporarily withhold an inverse
for that same Entry without skipping the group. Opening Edit alone does not
block, and Cancel returns eligibility if the evidence still agrees. None of
these inverses changes the separate new-note composer or its draft.

Undo is a convenience, not data assurance. Any unresolved Session operation
withholds Session Undo/Redo. Stop, Finish, explicit conflict resolution,
or any externally accepted change to that Session retires
the affected scene's entire app history, including interleaved Folder/Tag groups.
Resume begins a fresh editable period. Independent scenes and native text history
remain separate. Merely typing an unsubmitted Entry or navigating away does not
retire history. Compensation does not navigate, move focus, or rewind reading
position/emphasis; reading state is not durable Undo content.

Retirement removes actionable history and its unneeded local details. Pending
acceptance evidence remains available for exact recovery; original Session Facts
and authored content remain untouched. Start, Stop, Resume, Finish,
submit-and-Finish and Continuation stay outside Undo. See the
[integration rules](undokit-integration.md#active-session-progress-277).

### Session Delete and Restore Undo

An accepted single-item Delete or Restore retires the preceding whole-scene
Undo generation, including Folder and Tag actions. The visibility action becomes
the first group of a fresh generation. Its own Undo/Redo remains available without
reinstating the retired cooking history. A Restore must still match every deletion
the user agreed to restore. Stale consent and a Session that was already restored
create no compensating evidence or new group.

These actions change visibility only. They preserve Active, Stopped or Finished
lifecycle, Entry drafts, original Facts, snapshot, Closure and lineage. Ordinary
actions retain their confirmation and navigation. Undo/Redo does not ask again or
navigate to Deleted Items. When compensation hides the displayed Session, its
destination shows a deleted placeholder while its reading preferences stay intact.
Undo does not extend retention or recover pruned Sessions.

### Ingredient choices

Sessions capture explicit eligible choices from a Planned Cook, or use the
authored defaults when starting directly from a Recipe. A group with no default
can remain undecided. Choices are stored with the committed working amounts,
and changing a choice does not change the amount of either option. A yield
change keeps the choices and applies each option's own scaling policy.

Changing a choice is not evidence of using the newly selected ingredient.
Confirmed progress for an earlier option remains visible as a mismatch and can
be reopened explicitly, or the cook can choose that earlier option again.
Choice changes in an Active Session use the existing working-state history and
exact-retry path. Finished Sessions retain their closed choices and progress,
and a Continuation copies that context without changing the source.

## Synchronization and recovery

Accepted intentions are immutable causal Facts with stable retry identities.
Personal CloudKit synchronization transports them asynchronously; deterministic
set union and reconstruction define product meaning. Arrival order, timestamps,
device identity, CloudKit identity, and framework-event success never choose a
winner or prove global synchronization.

Missing roots or predecessors and well-formed unknown formats produce an
Unavailable Session, withheld from ordinary presentation while synchronization
may still complete. Positive invariant violations produce a Session Requiring
Recovery whose evidence remains retained and retryable.

Finished absorbs late or concurrent evidence without erasing it. Competing
Closures require explicit human selection from the observed candidates; timing
may support a recommendation but never a silent choice.

## History, deletion, and later use

[Session History](cooking-session-interface.md#history-and-navigation) lists
all retained ordinary cooks, including those whose Recipe is missing or
deleted. Recipe-specific history uses the same groups filtered by provenance.

Finished detail is observational. Continue Cooking submits one explicit
continuation intention and opens the resulting Active Session only after its
self-contained root is locally durable. The source remains unchanged; the new
root exposes its immediate source Session and Closure identities, inherits the
closed scale, progress, and Entries through newly minted Session-owned
identities, and starts with no Outcome. Those lineage identities explain
history but are not dependencies for reconstruction or deletion.

The application may offer a stale-Session nudge after three days since the
device last opened that Session. Its visit and dismissal state stay in ordinary
device-local preferences. The nudge can propose Resume, Stop, or returning to
Recipes to start another Session, but time and dismissal never create evidence
or change lifecycle.

Session Deletion is reversible disposition, separate from lifecycle. Any state
may be deleted, deletion never cascades, and causal Restore resolves only the
deletion evidence actually observed. Deleted Items and Recovery remain separate
surfaces. Physical pruning, Empty Deleted Items, expiry, and permanent erasure
require a later dependency-aware contract.

In the application, the ordinary action is named **Delete**. It asks for
confirmation, warns when known later Sessions descend from the selected Session,
and leaves those descendants, their Recipes, Entries, Closure, snapshot, and
Facts intact. Deleted Items preserves whether a Session was Active, Stopped, or
Finished. A concurrent Delete and Restore stays there as **Needs Attention**;
incomplete deletion evidence appears as **Waiting for Session Data** and can be
retried after synchronization brings more evidence.

Recovery is reserved for evidence that cannot safely become an ordinary or
deleted Session: logical-identity collisions, malformed or cross-Session
evidence, and competing Closures. Competing Closure resolution is offered only
when every observed candidate is complete. Selecting one records another
immutable piece of evidence; it does not rewrite or discard the alternatives.

### Editing from a Finished Session

**Edit** in Finished Session history opens the [Recipe editing workflow](https://github.com/ctwelve/KitchenMemory/issues/307).
The cook selects Entries or still photos to keep as references. The original
Recipe resumes its retained draft without replacing its edits, or starts a
draft from its current Revision. The cooked context, including the Session's
working yield, stays inspectable. Repeated selection of the same observations
from one Closure deduplicates without replacing the draft. A deleted original
must be explicitly restored before editing it, or the cook can choose a new Recipe.

**Create New Recipe** requires the exact fully authored Recipe Revision that
the Session cooked. If that Revision is missing, pruned, or otherwise
unavailable, the copy action is disabled. The Execution Snapshot remains
available for reading but cannot stand in for the original Revision because it
intentionally omits some Recipe content. A new Recipe retains the original
Recipe, Revision, Session, and Closure identities as provenance. It does not
turn the working yield, notes, or attachments into maintained content by default.

References remain in the device-local draft across Close and relaunch. **Add
Photo to Recipe** deliberately incorporates the validated processed bytes as a
gallery image, without importing its caption or target. Missing synchronized
bytes leave the reference visible and retryable. The draft and a later saved
Recipe own their copies independently of the Session's immutable photo
evidence. Recipe editing and photo history retain their ordinary ownership
boundaries. Saving publishes only the explicitly edited Recipe content and does
not change the Finished Session.

## Deferred work

- automatically promoting Entries or suggesting Recipe variants;
- repeated-pattern suggestions and AI-assisted interpretation;
- Session video capture and management beyond [still photos](cooking-session-photos.md);
- search, folders, tags, and durable Session organization;
- Live Activities and Siri commands for timers;
- deliberate Session merging, advisory soft locks, Handoff, or local-network
  discovery;
- shared-Kitchen membership and multi-person live cooking; and
- pantry deductions inferred from progress.
