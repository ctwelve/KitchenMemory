# Recipe revision reconciliation

Recipe authority exposes competing revisions without using revision numbers,
clocks, or device identity to choose a winner. A Recipe with competing Selection
heads appears as a comparison entry in the library instead of making unrelated
Recipes unreadable. A selected Recipe with another surviving branch offers the
same comparison from its reading toolbar. Deleted Items offers comparison when
competing selections prevent restoration; reconciliation keeps the Recipe deleted
until the person explicitly restores it.

The person chooses a starting Revision and can then take individual fields or
ingredient rows from any shown Revision. Field comparisons ignore revision-local
row identities but preserve authored ordering, unknown values, provenance, and
media references. Image payload availability is independent of an authored media
difference. No automatic proposal, publication, or selection occurs.

Comparison choices live in the existing device-local Recipe Editing Draft file.
An existing ordinary editing draft must be finished or discarded before a new
comparison starts. Reopening a comparison resumes its existing choices rather
than replacing them with a fresh snapshot. Ordinary editing remains available
after the starting Revision is chosen.

`RecipeReconciliation` records all compared parents and the observed Selection
frontier. Save Revision creates one immutable multi-parent Revision and explicit
Selection evidence through the existing atomic repository operation. The exact
Save command is frozen in the local draft before publication, so cleanup failure
or relaunch can retry it without creating another Revision. A later unobserved
selection remains competing; saving does not claim global synchronization.

Reconciliation preserves unedited authored values through the ordinary editor's
presentation conversions. It does not normalize unknown quantities, whitespace,
source capture, or ordering merely because a person compared revisions. Section,
ingredient, instruction, and Equipment row identities are regenerated for the
new immutable Revision as required by the existing physical schema; retained
media identities are unchanged.

The authority and schema rules remain in the [V5 persistence contract](recipe-authority-v5-schema.md).
No schema migration or synchronized draft storage is introduced.


## Ordinary existing-Recipe Save

An ordinary Save of a visible, readable Recipe with an unambiguous Selection
appends a new Revision, Selection, and one initiating-scene history receipt.
Undo and Redo append fresh Selections of the two captured Revisions. They do
not rewrite authored content, choose an arbitrary parent, or extend payload
retention. A new Save from an undone Revision clears the old Redo path without
discarding the earlier authored Revision or its media references.

An immediately unchanged draft closes without publishing or replacing Redo.
Publication preserves untouched authored fields through editor conversions.
Row identifiers and optional local image bytes are not authored changes, while
a replacement media identity is. A changed authority frontier is not a no-op,
even when projected content matches. A deliberately edited draft with an
already-stale base still publishes its original causal branch without undo
admission. It does not silently rebase onto a competing Selection. If the base
changes between preparation and rejection of a tracked Save, the draft becomes
editable again only once absence of acceptance and pending work is proved. A
subsequent explicit Save or Discard is required.

The device-local draft freezes the Save envelope and initiating history scope
before acceptance. A canonical receipt proves acceptance independently of
whether the draft has been removed. An accepted but retained draft can retry
cleanup without publishing or registering again. If its initiating scene was
explicitly disposed, another scene in the same owner/store/Kitchen can remove
the draft only after proving durable disposal and finding the exact acceptance
receipt. Unknown publication outcomes remain retained. A retained editing draft or
unreadable draft storage withholds Selection compensation for that Recipe.
First Save, reconciliation Save, standalone Selection, and Save of a retained
draft while deleted remain outside this Save history group.
