# Cooking Session interface

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

[Cooking Sessions](cooking-sessions.md) owns lifecycle, evidence and delivery.
This interface follows [#193](https://github.com/ctwelve/KitchenMemory/issues/193).
The [October walkthrough](history.md#completed-feature-checks) covered the
original integrated interface. Later features need their own native checks.

## Reading and progress

Design primarily for a device propped up while both hands are busy cooking,
while retaining native Mac pointer and keyboard use. Keep the entire recipe
readable in authored order so the cook can read ahead. The interface is a
reading surface with lightweight controls, not a one-step wizard or an
administration form.

- Visually emphasize a current instruction independently of its progress.
  Initially suggest the first unfinished step; let the cook choose another
  without completing or reopening anything.
- Give ingredient and instruction progress controls generous targets and
  accessible state descriptions. Reading text must never toggle progress.
- A deliberate rightward swipe can also complete a step. Keep explicit
  Complete, Skip and Reopen controls and named accessible alternatives.
  Leave leftward swipes unassigned and preserve vertical reading scroll.
- Wide layouts keep ingredients beside instructions. Compact and accessibility
  layouts present ingredients in a sheet without losing the reading position.
- Completing the currently emphasized step advances emphasis to the next
  unfinished step after it. It may slowly scroll only enough to reveal that
  step. Do not wrap automatically to an earlier unfinished step or Finish when
  there is no next step.
- Touch or manual scrolling interrupts that movement immediately, without a
  snap, later restart, or swallowed control tap. Only another deliberate
  completion of the current step may initiate another automatic scroll.
- No other progress action, scale change, incoming update, or Resume triggers
  automatic scrolling. Explicit navigation/jump actions and restoring a screen
  the person reopens are separate expressions of intent.
- Under Reduce Motion, update emphasis without animated travel and offer an
  explicit jump. Keyboard and VoiceOver focus stay on the control just used;
  give a brief completion/next-step announcement and an explicit way to move.
  Input modality does not weaken the rule that the person controls navigation.

Keep the screen awake by default only while an Active cooking screen is
visible, with an easy override. Restore normal sleep behavior on leaving,
Stop, or backgrounding. This does not change Session lifecycle.

Reading preferences retain emphasis, a step-relative or document-top offset,
and the awake override for that Session on this device. Stop, Resume and
relaunch preserve them. Missing preferences fall back to the first unfinished
instruction. A missing anchor returns to document top. Native viewport bounds
limit restoration. Only the window that completed a step may scroll or announce it.

## Notes and Outcome

Offer both a general Add Note action and contextual ingredient/step actions.
They open the same on-demand composer, with the contextual target preselected
when starting an empty draft. Existing notes remain discoverable beside their
targets and in the Session's notes. Preserve existing edit, retarget, and
withdraw capabilities.

There is at most one local Session Entry draft per Session. If a meaningful
draft already exists, any Add Note route reopens its exact text and existing
target. Never silently replace or retarget it. The person submits, discards, or
keeps editing before beginning another note. Dismissing the composer preserves
the draft. Different attempts at the same Recipe are different Sessions; do
not fetch another Session's draft merely because it was edited more recently.
The expectation of one or two concurrent cooks per Recipe is not a hard cap.
Recipe Editing Drafts remain separate.

Once a note is submitted, Retry refers to that exact retained submission and
identity. While it is pending, offer Retry instead of another Submit that
could create a duplicate. Text or target edits made after submission remain
the recoverable local draft and require a separate, deliberate submission
afterward. Retry never implicitly submits both versions. Intentionally creating
a later Entry with identical wording remains possible; text equality is not
submission identity. The originating window presents the composer while
the Session owns the shared local draft.

Place the optional Outcome near the finishing area. Choosing or clearing an
Outcome does not Finish; leaving it unset is valid. A Finished Session's
Outcome, notes, snapshot, scale, and progress are observational.

## Scaling and culinary judgement

Show a compact yield or scale summary near the title. Open detailed adjustment
on demand, with absolute presets **½×, 1×, 1½×, and 2× of the original snapshot**,
plus custom adjustment. Repeated taps do not compound a factor. Preserve the
existing explicit base selection for a range yield and always recalculate from
the immutable snapshot.

Allow factor-based scaling even when the Recipe has no numeric serving yield.
Show the factor without inventing a serving count. Missing yield alone does
not make a structured ingredient calculation uncertain.

At the first non-original scale that warrants explanation, show one relevant
banner per Session. Suggested wording, with only applicable clauses included:

> Serving yield isn't specified. Ingredient amounts are scaled where possible;
> marked amounts remain as written. Exercise your culinary judgement.

Remember dismissal in this Session's local reading preferences so changing
presets does not repeat the banner.
Contextual indicators remain available after dismissal and explain the actual
condition rather than giving every ingredient a generic warning:

- Exact linear quantities scale exactly; approximate quantities retain their
  approximation and ranges retain both endpoints.
- Fixed quantities stay fixed. Manual-review quantities invite judgement.
  Unparsed or unscalable authored amounts remain as written; do not invent
  precision for custom, missing, or textual quantities.
- Existing arithmetic failure remains an explicit failure of the scale change,
  not a partially successful calculation presented as complete.
- Cooking time, temperature, and authored method remain unchanged. Use small
  factual markers such as “Time kept as written” and “Temperature kept as
  written,” plus a discreet reminder to judge the method when scaling.
  Pan size, shape, oven behavior, and thermal mass can change the result;
  this interface does not calculate replacement cooking conditions.

[Display conversion](measurement-conversion.md) starts from the working
amount. Scaling does not infer changes to the method or recalculate nutrition.

## Lifecycle and failure handling

Ordinary navigation leaves the Session without changing its lifecycle. Keep
Finish visible in the cooking view; put Stop and Delete in a secondary menu.
A Stopped Session prominently offers Resume. Delete retains its existing
confirmation and reversible disposition semantics.

Use an in-view slide-to-finish as deliberate confirmation. Completing the slide
is the confirmation itself, not a request for a second generic confirmation.
Provide an equivalent named Finish action with confirmation for keyboard and
assistive technologies; essential completion must not depend on dragging.
Unchecked ingredients/steps do not prevent Finish and never cause it.

Review [pending photos and caption edits](cooking-session-photos.md#pending-photos)
before Finish. Notes and outstanding commands have their own consent rules.

- For an Active Session's meaningful draft, preserve the explicit add, copy,
  discard, or cancel choices. Add-and-Finish requires actual acceptance of the
  Entry before attempting Finish; terminal rejection is not acceptance.
- For a Stopped Session's meaningful draft, offer **Resume to edit note**,
  **Copy note and finish**, **Discard note and finish**, and **Cancel**.
  Resume opens the composer and abandons that Finish attempt; saving the note
  is followed by a new deliberate Finish. Never silently Resume.
- Keep ordinary save failures alongside the readable recipe in a persistent,
  compact explanation with Retry. Preserve the ordered pending work and draft
  across leaving/relaunch; do not offer an unsupported discard-and-finish path.
- If earlier unsaved work prevents accepting a Finish request, explain why the
  slide is unavailable. Finishing waits for local acceptance, not cloud upload.
- Once the explicit Finish request is retained, present “Finishing—waiting to
  save” when delayed and Retry on failure. Leaving or dismissing an explanation
  does not withdraw that request; do not label dismissal “Cancel Finish.” It
  retries with the same Closure identity, including after relaunch, and needs
  no second slide while its consent remains valid. Existing stale-closure
  rejection still requires a fresh explicit choice; no silent reauthorization.
- Remote Finish preserves a remaining draft for explicit continuation, copy,
  discard, or leaving unresolved. Continue maps its target through the captured
  baseline; it does not attach the note to an unrelated cook.

Normal local saves should be unobtrusive. Delayed saving is a rare recovery
case, not an excuse for constant ceremony. A pending Finish message is
presentation of an intention, not a fourth Session lifecycle state. Structural
Recovery and Deleted Items retain their existing, separate responsibilities.

## History and navigation

Group history into **Active**, **Stopped**, and **Finished**, newest first within
each group. Identify cooks with Recipe title, Session start date/time, and any
recorded Outcome; do not require custom names. Every Session stays reachable,
including older unfinished cooks and cooks whose source Recipe is absent or
deleted. Recent/current shortcuts may supplement the complete groups, never
truncate the only route to retained work. Recipe-specific history uses the
same arrangement filtered by retained provenance.

After Finish, keep the completed record visible, including snapshot, progress,
notes, and Outcome. It has ordinary Back navigation and explicit Continue;
active controls and “Up Next” prompts must not imply it is still editable.

Preserve the entry context through Finish and Continue. Back returns to the
overall or Recipe-specific history the person came from and preserves that
list's position. Entry directly from a Recipe retains its ordinary return
route. Continue creates a new Active Session from the existing domain baseline,
with readable predecessor lineage rather than raw identifiers. Neither routing
nor missing source Recipe data changes the inherited evidence contract.

## Native verification

Use [Xcode](agents/xcode.md) for signed tests and follow the
[accessibility policy](accessibility-engineering.md). Framework and hosted
tests cover restoration, scale, delivery, retry and navigation. UI automation
checks named destinations. The [prototype](history.md#native-interaction-prototypes)
and [October walkthrough](history.md#completed-feature-checks) preserve earlier
evidence and omissions.

On the candidate, check scroll interruption, swipe versus vertical scrolling,
lost taps, deliberate slide completion and its named alternative. Exercise
keyboard, VoiceOver, Switch Control, Reduce Motion, narrow and wide layouts,
and accessibility text sizes. Record the configuration and any omissions.
