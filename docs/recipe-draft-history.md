# Structured Recipe Editing Draft Undo

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

The Recipe editor records the deliberate ingredient row and section commands,
interpretation decisions, ingredient precision choices, instruction and equipment
commands, and yield quantity and scaling choices introduced in #288 and #290–#293.
Each effective command is one named group in the initiating logical window's
ordered Undo/Redo history. Typing, Simple editor heading insertion, disclosure
changes, and opening or closing precision controls do not create app groups.
Native text, including duration fields and numeric text entry, still goes to the
focused control's native Undo manager.

A draft group addresses the original draft and the affected authored identity.
A move relocates the current object, not a historical copy of its contents.
Membership changes check the affected row or section and the required neighboring
identities, including explicit boundaries. Add Step creates an atomic untitled
section and step only when the Simple editor had no section. Undo refuses to
erase later authored content. Undo of a precision decision restores compound
values where appropriate and preserves unrelated edits. Reversing the yield
scaling toggle restores its affected amount and unit without rewriting wording.
Rejected inverses do not create a reciprocal action.

Section edits project component placement through surviving section identities.
A deleted anchor falls to the next surviving section, or to the appended
position when none remains. Save applies the same rule when removing empty
untitled sections. Native heading Undo restores only the placements displaced
by that text edit and preserves later authored pin, quantity and placement edits.
Interpretation controls carry the displayed proposal and affected ingredient
values into admission; a delayed gesture cannot accept a replacement proposal.

Structured history is local to one device and one logical window, even when
both windows display the same local draft. Deliberate Close does not discard
the draft or its structured history. The draft identity remains eligible on
reopen and ordinary relaunch. Save freeze, replacement and Discard bar draft
inverses. A native inverse does not open or scroll to the target draft. If
structured history changes the ingredient text layout, the same native control
keeps its responder and viewport. It preserves typing actions in a prefix whose
UTF-16 ranges are proved unchanged and retires incompatible local actions.
Ordinary typing and precision-only changes do not replace the control or register
duplicate structured actions.

## Persistence and recovery

The draft operation is a distinct typed operation on the same per-window
UndoKit session as saved-Recipe and Session commands. The draft file still uses
version 1. Older files omit an optional directional delivery witness, so reading
existing drafts needs no migration. Existing saved-Recipe and Session group
formats are unchanged. Draft group payloads and their version-1 preparation
journal are device-local. Intermediate development-only draft-history encodings
before this format landed are not a migration source.

The December repairs add displaced component occurrence evidence to local
section effects and placement evidence to hero-photo membership effects.
Intermediate development payloads lacking that evidence are not a migration
source. Unsafe history is withheld; current authored Recipe and draft meaning
must remain intact.

A prepared delivery is retained before editing the live draft. Its current
directional witness is written atomically with the authored state in the local
draft document. A failed draft write leaves the visible accepted edit reversible
in memory and leaves the normal storage failure flag set. A successful later
write persists the latest direction and the corresponding draft together. On
relaunch the scene withholds a direction without matching recovered evidence.
Availability checks do not execute Undo or Redo or reconstruct missing edits.
An inverse still checks the actual state before changing it and a rejected group
grants no Redo. The current UndoKit release
withholds ordinary traversal across an invalidated retained group. This does not
change any unrelated authored content.

The real local store tests cover mixed ordering, failures on removal or reversal,
relaunch, stable identities, and conflicts and later authored corrections.
The graphical maintainer walkthrough for yield and native duration-field
Undo/Redo and interactive focus or accessibility acceptance are separate
evidence. The business-logic tests do not establish those visual behaviors.
