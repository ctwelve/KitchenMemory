# Cooking Sessions

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted 0.2 product contract
- Decided: 2026-08-27

A Recipe Revision describes maintained intent. A Cooking Session records one
device-independent performance of that revision without silently editing it.
The performance may move among one person's devices, but simultaneous live
cooking, device ownership, and multi-person collaboration are not 0.2 promises.

The precise evidence and storage contracts live in
[Cooking Session V3](cooking-session-v3-schema.md). The ordered implementation
route lives in the [0.2 roadmap](https://github.com/ctwelve/KitchenMemory/blob/4a930de84c1180ad2736598c89dec38f200af2c7/docs/roadmap-0.2.md).

The [agreed next interface](cooking-session-interface.md) records the
2026-09-26 #193 design, including reading, progress, notes, scaling, Finish,
history, restoration, and failure presentation. Its implementation is pending;
the versioned interface descriptions below document the existing foundation.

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

A Session has three initial lifecycle states:

- **Active** accepts progress, working-scale changes, Session Entries, and
  Outcome changes.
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

The 0.1.3 lifecycle shell implements this boundary directly. Start captures the
exact selected Recipe Revision, and the library exposes every ordinary Active
or Stopped Session as a distinct device-local discovery row. Entering, leaving,
sleeping, terminating, and relaunching only change or restore presentation
selection. Stop, Resume, and confirmed Finish are the only shell actions that
submit lifecycle intentions.

The app-owned `CookingSessionDelivery` retains pending intentions in an ordered device-local outbox
before they cross Logic. Independent progress and scale actions may accumulate
without replacing one another. Retries preserve order and reuse the same
Session, Fact, or Closure identity after an interruption or ambiguous failure;
each item normally clears only when Logic returns its locally durable accepted
projection. The typed terminal exception is a command that Logic definitively
rejects because its source Session is already Finished: only that now-impossible
identity clears. Any exact Entry draft remains separately local for explicit
continuation, confirmed copy, or discard. The outbox is not synchronized and
does not imply that another device has received the evidence.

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

During an Active Session, the cook may:

- account for or reopen an ingredient row;
- complete, skip, or reopen an instruction step;
- replace the working scale and resulting structured quantities;
- move backward and forward without losing progress;
- submit exact authored Session Entries for the whole Session or one stable
  snapshot element; and
- optionally set, change, or clear a coarse Session Outcome.

Progress records resulting state rather than toggles or deltas. An ingredient
check means “accounted for during this cook,” not precise pantry consumption.
Conflicting progress uses a nonhiding ordinary presentation until the person
resolves it.

The 0.1.4 interface reads only the retained Execution Snapshot and Session
projection. It preserves authored section and row order, marks the first open
instruction as what is up next, and leaves every completed or skipped step
available to reopen. Ingredient progress remains the intentionally modest
accounted/open distinction. Working-yield changes produce a complete
Session-owned scale replacement by recalculating from the immutable snapshot,
never from a previously scaled value or the current Recipe.

The same semantic content recomposes for available container space rather than
platform identity: Compact below 540 points, Regular from 540 points, and Wide
from 900 points. Accessibility Dynamic Type sizes retain Compact reading order
at every width. Buttons, menus, headings, state values, and stable
Session-owned identifiers provide native keyboard and assistive-technology
semantics without creating a parallel platform-specific interaction.

## Session Entries and Outcome

A Session Entry is exact user-authored text, optionally anchored to one
Session-owned ingredient or instruction identity. It does not carry a deviation
enum, reason, input-modality marker, inferred structure, or automatic Recipe
meaning.

Entries may be causally revised, retargeted, or withdrawn without deleting
earlier evidence. A local meaningful draft survives navigation, Stop, and
process relaunch. Finish and remote Finish must offer explicit handling for that
draft; no path silently loses or misassigns it.

The 0.1.5 interaction keeps that draft in application-owned device-local
storage, separate from the device-local pending-intention outbox. Submission
preserves the exact authored Unicode text and clears the draft only after Logic
confirms local durability. Finish offers add, copy, discard, and cancel choices.
If remote Finish arrives first, the person may continue into a new immutable
Session, copy the draft, discard it, or leave it unresolved; continuation maps
the target through the captured continuation baseline instead of silently
retargeting it.

[#245](https://github.com/ctwelve/KitchenMemory/issues/245), delivered in
[#261](https://github.com/ctwelve/KitchenMemory/pull/261), corrected Entry retry:
Retry saves the original submission, newer text/target edits remain a draft,
and a later Entry requires a separate deliberate submission. Undo delivery
preserves those boundaries; it never treats an uncertain submission as cancelled.

## Active Session Undo

Ingredient and instruction progress, committed working-scale changes,
optional Outcome choices, and ordinary Session Entry edits join the initiating logical scene's chronological
Folder/Tag Undo timeline. Each deliberate changed state earns one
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
and authored content remain untouched. Working-scale and Outcome compensation
are delivered by #278 and #279, and ordinary Entry compensation by #294 and
#295. Start, Stop/Resume compensation, Finish, submit-and-Finish, and
Continuation remain excluded. See
[the agreed policy](https://github.com/ctwelve/KitchenMemory/issues/242#issuecomment-6353741632)
and [integration details](undokit-integration.md#active-session-progress-277).

Session Outcome is optional and distinct from lifecycle. Its initial coarse
values are great, okay, and unsuccessful. Finishing with no Entries or Outcome
remains useful history and does not manufacture a conclusion that the Recipe
was followed or was excellent.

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

## History, deletion, and later use

Sessions remain independently discoverable when their source Recipe changes,
is deleted, or is temporarily absent. Finished history opens observationally
from its self-contained evidence and may later source a deliberate Recipe
workflow only because it is immutable.

The 0.2.0 history interaction gives Sessions their own navigation destination
and a Recipe-context route. It keeps a device-local current convenience first,
shows other Active and Stopped work as recent Sessions, and lists Finished
history from retained Session evidence rather than from the Recipe Library.
Several live Sessions remain independently selectable; selecting one does not
Stop, Resume, Finish, or transfer ownership of another.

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

### Agreed Recipe editing scope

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

## Device-local timers

The app can start independently named countdowns from the Session or an
instruction. They remain device-local presentation state, not Session evidence.
See [Cooking Session timer scope and native limits](cooking-session-timers.md).

## Deferred work

The following do not belong to the 0.2 flow:

- automatically promoting Entries or suggesting Recipe variants;
- repeated-pattern suggestions and AI-assisted interpretation;
- Session video capture and management beyond [still photos](cooking-session-photos.md);
- search, folders, tags, and durable Session organization;
- Live Activities and Siri commands for timers;
- deliberate Session merging, advisory soft locks, Handoff, or local-network
  discovery;
- shared-Kitchen membership and multi-person live cooking; and
- pantry deductions inferred from progress.

These later features must preserve the central distinction: a Recipe is
maintained intent, while a Cooking Session is retained cooking reality.
