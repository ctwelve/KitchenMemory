# Kitchen Memory

Kitchen Memory preserves the distinct human truths of maintained recipes and what actually happened during cooking without manufacturing precision or silently rewriting history.

## Kitchen ownership

**Kitchen Owner**:
The account-scoped identity permitted to own and reconcile one Kitchen. The identity is opaque and carries no person-facing name or contact information.
_Avoid_: User account, Apple ID, member

## Recipe authority

**Recipe**:
The durable Kitchen-owned identity of one maintained dish across all of its authored revisions, selections, and library disposition.
_Avoid_: Recipe file, current version

**Recipe Editing Draft**:
A device-local recoverable working copy that has not yet become shared maintained intent; it may disappear without changing Recipe history.
_Avoid_: Recipe Revision, synchronized draft

**Recipe Revision**:
One immutable synchronized representation of maintained Recipe intent, with explicit zero-, one-, or multi-parent ancestry.
_Avoid_: Autosave, database version

**Recipe Component Link**:
One authored occurrence of another maintained Recipe, with a pinned Recipe Revision, amount as written, and optional placement in the parent Recipe. A later current Revision never updates a pin implicitly. A nested occurrence is identified by the path of links from its root.
_Avoid_: Embedded copy, latest Recipe, automatic import

**Recipe Save**:
An explicit idempotent intention that creates or extends a Recipe by accepting one complete Recipe Revision.
_Avoid_: SwiftData save, sync event

**Recipe Selection**:
Immutable evidence choosing one existing Recipe Revision for current presentation while naming the prior selections the choice observed.
_Avoid_: Last edited revision, mutable current pointer

**Recipe Deletion**:
A deliberate instruction to remove a Recipe from ordinary library presentation while retaining its authority evidence for synchronization, restoration, and later pruning.
_Avoid_: Revision deletion, permanent erasure

**Recipe Tombstone**:
The compact authority evidence retained after Recipe payload is pruned so delayed synchronized data cannot silently resurrect the Recipe.
_Avoid_: Empty Recipe, deleted row

## Planning

**Planned Cook**:
A Kitchen's plan to cook one pinned **Recipe Revision** at a chosen yield, with its own readiness and shopping decisions.
_Avoid_: Cooking Session, shopping list

## Cooking sessions

**Cooking Session**:
One device-independent performance of a Recipe Revision, recording what happens while cooking within its own durable context.
_Avoid_: Cooking mode, recipe edit

**Execution Snapshot**:
The immutable, self-contained cooking context captured from a Recipe Revision when a Cooking Session starts; the source revision remains provenance rather than a runtime dependency.
_Avoid_: Recipe copy, live recipe reference

**Active Session**:
A Cooking Session that may accept progress, Session Entries, scale changes, and other cooking evidence, whether or not its interface is currently visible.
_Avoid_: Open session, foreground session

**Stopped Session**:
A deliberately dormant Cooking Session that may be resumed but accepts no cooking evidence until it becomes active again.
_Avoid_: Abandoned session, paused session

**Finished Session**:
An immutable Cooking Session whose cook has explicitly declared the performance complete; only a Finished Session may serve as the durable source for derived work, and further cooking begins through Session Continuation.
_Avoid_: Closed session, archived session

**Session Entry**:
One confirmed, session-owned piece of authored cooking reality, optionally anchored to one element of the Execution Snapshot.
_Avoid_: Deviation, annotation, change record

**Session Photo**:
A still image attached to a **Cooking Session**, optionally captioned and associated with an ingredient or instruction.
_Avoid_: Recipe photo, Session Entry

**Session Entry Draft**:
A recoverable working note belonging to one Cooking Session, optionally aimed at one element of its Execution Snapshot, distinct from a confirmed Session Entry.
_Avoid_: Recipe Editing Draft, confirmed Session Entry, ingredient-owned draft

**Session Fact**:
Immutable evidence of one accepted cooking intention whose causal context allows device-independent reconciliation without making clocks or devices authoritative.
_Avoid_: Event log row, mutable activity record

**Session Closure**:
Immutable evidence that seals one complete observed Session frontier and makes the resulting Finished Session stable enough to source later work.
_Avoid_: Finished flag, mutable status

**Session Outcome**:
An optional coarse assessment of the overall cook, distinct from whether the Cooking Session is Finished.
_Avoid_: Recipe rating, completion state

**Session Deletion**:
A deliberate instruction to remove a Cooking Session from ordinary library presentation while retaining its evidence for synchronization, restoration, and later pruning; deletion is independent of session lifecycle.
_Avoid_: Finish, Stop, permanent erasure

**Session Continuation**:
A new Active Session created from the self-contained inherited baseline of a Finished Session; the source remains immutable and lineage remains available even when ordinary presentation appears flattened.
_Avoid_: Reopened session, repeated cook

**Unavailable Session**:
A known Cooking Session whose retained material is not yet sufficient to reconstruct its complete Execution Snapshot; it is withheld from ordinary presentation without being declared corrupt.
_Avoid_: Partial session, corrupt session

**Session Requiring Recovery**:
A known Cooking Session whose available evidence positively violates a reconstruction invariant; its evidence remains retained and retryable outside ordinary presentation.
_Avoid_: Deleted session, unavailable session

## Library retention

**Deleted Item**:
A Kitchen-owned object deliberately removed from ordinary library presentation while its evidence is retained for synchronization, restoration, and later pruning; its original domain kind and lifecycle remain intact.
_Avoid_: Permanently erased item, finished item

**Pruning**:
The dependency-aware physical removal of retained data that is no longer needed to reconstruct, explain, synchronize, or restore any surviving item; pruning remains distinct from user-visible deletion.
_Avoid_: Delete, Empty Trash, permanent erasure

## Recipe organization

**Folder**:
A Kitchen-owned location in an acyclic hierarchy that may contain other Folders and the primary placement of Recipes; a Recipe belongs to at most one Folder.
_Avoid_: Recipe category, Tag, Revision container

**Unfiled**:
The computed set of Recipes without a live primary Folder, rather than a stored Folder identity.
_Avoid_: Root Folder, default Folder

**Folder Collision**:
Separate live Folder identities sharing the same normalized sibling name and awaiting a person's Merge or Rename decision.
_Avoid_: Duplicate Recipe, automatic deduplication

**Tag**:
A flat Kitchen-owned classification identity that may be assigned to many stable Recipes, each of which may have many Tags.
_Avoid_: Folder, Recipe keyword, cuisine, category

**Tag Collision**:
Separate live Tag identities sharing the same normalized Kitchen-wide name and awaiting a person's Merge or Rename decision.
_Avoid_: Automatic deduplication, duplicate Recipe

**Smart Folder**:
A Kitchen-owned named live search over Recipes with a stable identity, versioned criteria, and a retained matching locale. Its matches never confer Folder placement or Tag membership.
_Avoid_: Virtual placement, automatic Tag, cached Recipe list
