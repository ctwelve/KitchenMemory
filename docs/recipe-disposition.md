# Recipe deletion and restoration

Delete Recipe changes the disposition of the stable Recipe aggregate. It keeps
immutable Revisions, ancestry, selections, provenance, media, and device-local
editing drafts. Existing Cooking Sessions retain their own Execution Snapshots
and remain usable. Saving a retained draft adds evidence without restoring the
Recipe; restoration is a separate explicit intention.

`RecipeDeleteCommand` and `RecipeRestoreCommand` are caller-owned Codable values.
Keep the complete command, including its identity and timestamp, when retrying.
The Recipe repository accepts each command in one isolated local transaction.
Delete writes one deletion row; Restore carries an explicit `RecipeRestoration`
identity for each observed deletion. There is no separate Restore batch identity.
Each persisted identity binds its deletion, Recipe, Kitchen, and restoration date.
Keep the same resolution list on retry. Exact retries coalesce; a row identity reused with
different content is rejected. Neither operation removes payload or invokes
Kitchen reset or sample-pack replacement.

Restore resolves only the deletions captured when the person began the action.
A concurrent unobserved deletion keeps the aggregate hidden. Timestamps describe
the action and never select the winner. Save and Selection evidence remain
independent of disposition, so a concurrent Save cannot resurrect a Recipe.

Deleted Items includes Recipes alongside Cooking Sessions. Complete deleted
Recipes offer Restore; missing or unsupported evidence displays a waiting state,
and conflicting or invalid evidence displays a recovery state. These states do
not pretend restoration is currently possible. A refresh can make late content
available without recreating a live Recipe. Failed presentation commands retain
their original identity for an explicit retry during the current app process.
After relaunch, persisted authority remains the source of truth; initiating a new
action creates a new command.

The existing [V5 authority contract](recipe-authority-v5-schema.md) owns the
scalar disposition rows. This feature adds no schema version and no pruning,
automatic sample removal, or permanent-erasure operation. Dependency-aware
pruning and recovery of evidence arriving after pruning are documented in
[Recipe payload retention](recipe-retention.md).


## Scene history

The initiating library scene records an accepted single-Recipe Delete or Restore
as one group alongside Recipe Save, Folder, Tag, and Session operations. Undo
Delete resolves only the deletion produced by that group. Undo Restore appends a
fresh deletion, and Redo Restore resolves that fresh deletion. No compensation
renames an old deletion, expands restoration consent, or asks for confirmation
again. Repeating a request that would add no effect does not add a group.

A first, explicitly confirmed Restore can still leave the Recipe hidden behind
an unobserved deletion. Compensation instead checks the exact current witness
and refuses outside evidence. Only same-scene accepted receipts can advance an
earlier action's witness. For example, Save → Delete → Undo Delete → Undo Save
retains the new Revision while reselecting the prior one. Outside deletion and
restoration do not preserve that history just because the Recipe is visible
again. Required payload loss or pruning prevents compensation.

Retained drafts are unaffected by disposition and are not a barrier to it.
Compensation does not open Deleted Items or select a different Recipe. If the
displayed Recipe becomes hidden, the detail destination stays in place with a
deleted-item placeholder until the person navigates away or restores it.

## Merge before deleting a component

A maintained component cannot be deleted while a current Recipe still uses it.
Review Component Merge identifies every direct current parent and lists the
immutable pins and exact local multipliers. A draft for an affected Recipe,
competing authority, or an unresolvable scale withholds the merge. Finish or
discard the draft, settle the choice, or resolve the quantities in the parent
before reviewing again. Authored textual, fixed, and manual-review quantities
remain authored values. No numeric interpretation is inferred.

Confirmation creates a new immutable Revision for each current parent, copying
the pinned ingredient and instruction sections into their authored positions.
Each inlined occurrence also keeps its equipment requirements in their original
wording and quantities. Equipment counts are not scaled with ingredients.
The copied values retain attributed source, pinned version, original amount,
and established multiplier as provenance, not as live component links.
Existing links to other components stay linked. Earlier parent Revisions and
cooking snapshots are not rewritten.

The checked parent Saves, subsequent component deletion, and history receipt
are one store transaction. An interruption can therefore leave either the
unchanged state or the entire reviewed result, never a sequence of partially
saved parents. Recovery reuses the retained delivery and canonical receipt.
Undo restores the component and selects all prior parent Revisions together.
Redo selects the already accepted merged Revisions and records a new deletion.
New dependents or changed expected Recipe evidence block the whole reversal.
