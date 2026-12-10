# Recipe payload retention and Recovery

`RecipeRepository.maintainDeletedRecipes(in:at:)` is the explicit, clock-driven
maintenance boundary. It rechecks eligibility and commits payload removal and
compact authority evidence in one isolated transaction. Repeating a completed
pass is harmless. Automatic opportunities now use the shared
[records-maintenance boundary](records-maintenance.md); they never claim synchronization completion.

A complete deleted Recipe becomes eligible only after every unresolved deletion
with a known date is at least 30 days old. Unknown legacy dates, incomplete
aggregates, and contradictory evidence remain retained. Restoration before a
pass removes eligibility. A newer concurrent deletion starts its own recovery
window.

Pruning removes the Recipe root, all its revision payload families, and the
covered Save, Selection, Deletion, and Restoration rows. It records revision
heads, selection heads, and disposition identities in the V5 frontier codec.
The tombstone promises at least five years of retention, using a conservative
1,830-day horizon that covers leap years. Expiration
requires both the stored promise and that minimum horizon to have passed, and
no late evidence may remain. Multiple tombstones must all be eligible.

References from surviving revisions (including partially delivered manifests),
shared section identities, Recipe Component Links, and media keep payloads
retained. Ordinary deletion is rejected at authority acceptance while a current
maintained Recipe depends on the source. Locally visible competing selections are
checked conservatively. An older or deleted parent does not forbid ordinary
deletion, but its surviving Revision still pins the source payload and private
media. A retained Revision can protect a pin while its parent's authority is
still arriving. Ordinary dependency listings require locally owned authority.
Physical retention works at Recipe-aggregate granularity and keeps
unreadable dependency evidence rather than guessing. Local acceptance does not
claim to know concurrent operations that have not arrived. A Cooking Session's self-contained Execution Snapshot does
not pin its source Recipe or Revision solely for provenance. Its media references
remain hard dependencies. Unreadable dependency evidence blocks pruning rather
than guessing. Unowned orphan rows with no recoverable ownership or age are not
deleted speculatively; descendants owned by an eligible revision are removed
with it. The shared long-horizon orphan sweep preserves these ambiguous rows.

Any retained Recipe root or authority/payload arriving behind a tombstone enters
Recovery, even before a full revision can be decoded. It cannot restore the old
identity. Recovery can offer individually readable, non-colliding revision
content; missing or ambiguous content stays unavailable. The person confirms an
explicit loss warning before creating a new device-local editing draft. Saving
that draft creates a new Recipe with no ancestry claim on the pruned aggregate;
section, ingredient, instruction, and Equipment identities are copied freshly.
The original evidence remains in Recovery and the tombstone remains retained.

No schema change is introduced. The [V5 authority contract](recipe-authority-v5-schema.md)
and [deletion contract](recipe-disposition.md) remain authoritative.
