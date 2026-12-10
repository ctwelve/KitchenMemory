# Session photos

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

## Accepted evidence

Photos belong to a Session, separately from text Entries. A person can attach a
still image while a Session is Active. A photo can have an optional caption and a
Session-wide, ingredient, or instruction target. The camera is offered where the
mobile platform reports that it is available. The iOS Photos chooser grants
access only to the selected images. File import is available on both platforms.
Preparation uses the same 20 MiB input and 2400 pixel output limits as
Recipe media, physically orients pixels, and writes a new JPEG without source
metadata. Neither the original file nor the camera library is the byte authority.

An attachment is accepted only when its immutable identity, normalized byte
commitment and usable JPEG have been written together. Approved attachments in a
single picker batch form one action. A partial batch shows the loss before the
person chooses to attach the available photos or cancel. Captions, targets and
withdrawals append their own evidence. An ordinary withdrawal no longer displays
the photo but does not erase accepted facts or their byte ownership.

Finish commits photo identity, byte digest, exact caption, target and lineage.
The legacy commitment remains byte-identical for photo-free Sessions. An amended
commitment format applies when a photo is included. Photo pixels are not part of
the Session projection. A peer that receives metadata before its private payload
can open the sealed Session and see a placeholder, caption and target. Pixels
become available when the independently fetched payload verifies. An older build
that does not recognize the photo evidence cannot safely reinterpret that Session
as photo-free.

## Pending photos

A device-local, versioned staging manifest records the picker batch identity,
preparation time, captions and targets separately from its JPEG files. Pending
photos are not accepted Session evidence. Exact retry preserves these identities
across reopening. If receipt delivery was lost, the app checks the receipt before
removing local staging files or starting another action. Files can remain after
an interruption at the local cleanup boundary. They are not evidence of an
additional attachment.

Staging files are isolated by Kitchen Owner, managed-store scope and Kitchen.
Older unscoped development files stay untouched for manual recovery; opening a
new scope never adopts or deletes them. Reset must clear the active scope's
local work successfully before deleting the shared library.

Before local Finish, a person can attach reviewed photos, discard unsubmitted
work or return. If acceptance may already have happened, the app offers retry or
return until it can determine that outcome. A remote Finish leaves the pending
photo files and captions available. The person can map them into an explicitly
opened Continuation, export the JPEGs and a captions manifest, discard unresolved
staging where safe, or leave it in place. A Continuation never inherits already
accepted attachments automatically. A transferred photo can name only the
Continuation’s verified source Session. Recipe copies, if requested independently,
need their own authorized media owner and do not transfer Session ownership.

Choosing a Continuation freezes its identity, start time and replacement
attachment batch identity in the staging manifest before attempting the root
write. If the root succeeds but moving local work fails, retry and relaunch use
that same Continuation. A stale picker callback cannot recreate staging after
the explicit reset that invalidated its import token. A remote Finish does not
invalidate a legitimate pending selection.

For a Stopped Session, the attachment choice explicitly says **Resume and Attach
Photos**. It resumes the same cook before accepting any attachment, then returns
to the remaining Finish decisions. A failed or uncertain delivery retains the
original work for retry.

Edits to an accepted photo's caption require an explicit **Save**. Unsaved text
belongs to its library window and survives replacement of the photo row or a
remote Finish. Local Finish warns before discarding it; returning allows the
person to Save while the Session is editable. If the photo is no longer
editable, the window retains the exact text for Copy or explicit Discard.
Saving an earlier submission never clears newer typing entered during delivery.
That includes typing back to the value displayed before the submission.

## Undo and retention

Attachment, caption, target and withdrawal use the same accepted chronological
history as other ordinary Session actions. A batch reverses as a whole. Replay
preserves IDs, exact captions and targets. It can restore a withdrawn photo only
with exact evidence for the presently accepted withdrawal and verifiable JPEGs
for every restored item. An unsafe reversal does not create a reciprocal action.
Inactive Sessions and external evidence still enforce the existing history
boundaries. While an inline caption is actually dirty, its draft does not become
an app action and its editing takes precedence over the relevant reversal.

Adding a Finished Session photo to a Recipe gallery earns the same Undo/Redo
step as an ordinary gallery addition. Undo removes that gallery membership while
retaining the Finished Session reference and its exact bytes. Redo restores the
same gallery photo; neither direction changes the source Session.

Concurrent edits to one photo require an explicit choice of a reviewed version
or withdrawal. Resolution records the exact competing photo frontier and refuses
an unseen newer version. A Stopped cook must Resume before resolving. Resolution
is outside ordinary Undo and retires the preceding chain, preserving the prior
Facts and byte ownership. A Finish definitively refused for these conflicts is
retired so it cannot block resolution; the person must request Finish again.
An uncertain write remains pending.

Session withdrawal, Delete and history rotation do not reclaim accepted payloads.
There is no general asset collector in this slice. A future collector must prove
that no retained Session, Recipe revision, draft or history reference owns the
bytes. An authorized Kitchen reset remains the scoped exception.

## Verification boundary

Focused store and codec checks cover pinned photo-free commitments, fresh and
reopened attachment, delayed payloads, partial staging, pending Continuation,
batch replay, receipt loss and external interference. A signed native walkthrough
still needs to exercise camera permissions, real pickers, accessibility, command
priority and cross-device synchronization before release acceptance. Competing
photo revisions retain all versions until explicit conflict resolution.
