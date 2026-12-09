# Recipe media

Private Recipe images are optional authored content. Reading reserves hero space
only for a decodable image explicitly assigned the hero role. Missing, delayed,
or unsupported images leave the textual Recipe available.

The native editor imports image files selected through the system picker. It
rejects inputs larger than 20 MB and decodes the first frame into an oriented
JPEG no larger than 2400 pixels on its longest edge. Encoding the decoded image
omits source metadata such as location. Errors reveal neither file paths nor
image contents. The person can preview, describe, replace, and remove the hero.

Recipe Editing Drafts retain selected bytes in their existing atomic local
document, including frozen Save commands. Close and failed publication preserve
that document; Discard removes the draft without changing shared authority.
Saving retains stable media identities and creates an immutable Recipe Revision.
An omitted media collection in an older draft preserves the original media;
an explicitly empty collection removes it from the new Revision.

`RecipeMedia.assetName` remains the logical image reference: bundled media uses
its existing resource name, while private media uses `private-image:sha256:`
followed by the selected bytes' digest. Private references never use bundle
lookup or remote URL fetching. The canonical Recipe Revision codec includes
this reference and accessibility description but excludes the optional local
`imageData`. Availability therefore cannot change authority digests. Resolved
bytes must match the reference before presentation.

Schema V6 adds only `RecipeImagePayloadRecord`, with scalar Revision and media
identities and optional externally stored image bytes. V1–V5 definitions remain
unchanged and V5 migrates through an additive lightweight stage. SwiftData's
private CloudKit configuration transports these records; image availability
makes no assertion of global synchronization completion. Exact Save retry can
replenish missing bytes without creating another Revision.

Replacement and removal do not erase older Revision payloads. Cooking Session
Execution Snapshots continue to contain only `SessionMediaReference`, never
image bytes. Dependency-aware reclamation remains governed by the Recipe
pruning work; this media slice introduces no automatic image garbage collection.
The gallery uses the same media representation, independently of hero selection.
Multiple selected files are accepted into the local draft together. Explicit
Move Up and Move Down actions reorder only gallery entries, retaining identities,
descriptions, and non-gallery roles. Reading preserves authored order and shows
an unavailable message and retained description for missing images.

Production CloudKit schema promotion and signed cross-device acceptance remain
release operations, separate from deterministic local and hosted tests.

## Structured photo history

Adding, replacing, or removing the hero, removing or moving a gallery item,
and adding the accepted gallery images from one picker visit each record an
ordered local Undo group. Gallery batches are atomic. A move only changes the
order, so a description correction follows the moved image. Typing a description
still uses native text Undo.

Removing a hero records its place among all draft photos. Undo restores it at
that place while its neighboring identities still match. Redo of a hero addition
keeps photos appended later in a different window after the restored hero.

Adding a referenced Finished Session photo records an ordinary gallery addition
in the initiating window. Undo removes the gallery copy and keeps the Session
reference available. Redo restores the same gallery identity and processed bytes.
The Session caption and target stay with the reference.

Photo history keeps exact available processed bytes in a device-local,
content-addressed directory beside the initiating window's history. UndoKit
retains references to those copies with the ordinary shared group depth.
Consolidation and a coherent required-object census determine when a copy can
be deleted. Shared bytes remain available until the last retained group releases
them. Cleanup never edits the separate bytes embedded in live drafts or saved
Revisions. A photo that was already unavailable is restored as its original
reference, identity, role, and description without requiring an import.
Durable scene disposal and generation retirement release their own history-only
copies after the scene disconnects. A later launch retries interrupted cleanup.

If exact available bytes cannot be secured, removal or replacement leaves the
old photo alone. A confirmed Remove Without Undo or Replace Without Undo makes
the requested change without creating an inverse. Replacement confirmation is
available only after a new processed image is ready. That explicit non-history
change does not clear unrelated window history. Existing photo inverses still
require their recorded authored identity and placement. Cancel leaves the original
alone.

The [structured draft history contract](recipe-draft-history.md) governs window
ownership, failed local draft writes, Close/relaunch, Save freeze, and Discard.
