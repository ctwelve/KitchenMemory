# Planned Cooks and shopping

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

The first Planned Cook workflow is manual. It needs no pantry setup. A Planned
Cook belongs to a Kitchen and pins one maintained Recipe Revision and desired
yield. The cook may add a calendar day, with no time or reminder. Several Plans
for the same Recipe remain independent. A later save or selection in the Recipe
Library does not update an existing Plan silently.

## Readiness and shopping

Ingredients start unchecked. Choose **Have It**, **Need to Buy**, or **Skip** as
appropriate. These choices are planning context, not evidence of cooking. Only a
current **Need to Buy** decision contributes to active shopping. The request
defaults to the recipe amount, or the cook may supply a positive exact amount
or wording such as “one small bag.” The shopping view groups by Plan and does
not merge contributions, even for matching ingredient names.

A purchase is stored separately from the request. The cook may record an exact
partial amount or choose **Bought** to satisfy the request without recording a
receipt or exact amount. Correcting or removing a purchase keeps its evidence
and can reopen a request. No choice creates a pantry receipt.

**Bought** and partial purchases apply to the requirement and request shown
when the cook chose the action. When that contribution changes before the
purchase is recorded, Planning refreshes it so the cook can review it again.

Exact compatible purchases can reduce a numeric remainder. This slice compares
the same authored unit and package, with no inferred conversions, fuzzy totals
or aggregation across Plans. Incompatible purchase evidence is retained but
does not invent a reduction.

### Ingredient alternatives

A structured choose-one group starts at the authored default, or undecided when
none was authored. Only the chosen option contributes a requirement to shopping.
Switching options asks for fresh review of that requirement. The old option's
choices and purchases remain identifiable but do not count toward the new one.
When only one row survives in a newer Revision, it behaves like an ordinary
ingredient. An undecided or competing group does not prevent Start.

## Revision, yield, and lifecycle

An explicit version or yield change recomputes requirements from the pinned
Recipe. Decisions carry forward for stable ingredient IDs whose requirements
did not change. Changed requirements start unchecked and show the prior
requirements, including those the cook had left unchecked. Earlier decisions
retain their shopping wording. New ingredients are unchecked. Removed
ingredients show their last requirements, earlier choices and purchases
outside active shopping. When old and new amounts are exact and compatible,
the review shows the difference. Reconfirming a changed request may apply
earlier compatible purchase evidence to its new amount.

Cancellation removes the Plan's outstanding shopping but keeps its purchase
history. Deletion removes the Plan from ordinary presentation without removing
its Recipe or any independently owned Cooking Session. The planning evidence
and observed deletion markers remain available for restoration. A Plan with
purchases or linked Sessions asks for confirmation before deletion. If those
records change before deletion, review the refreshed Plan and request deletion
again.

## Start Cooking and Plan Again

Starting from a Plan captures its pinned version and working yield in a new
Cooking Session. Unchecked ingredients and outstanding shopping do not prevent
Start. Readiness choices remain advisory and never record progress on a Session.
Start and Finish leave outstanding shopping active. Later Plan corrections do
not rewrite what happened in the Session.

One local write accepts the Session root and its Plan link. Opening a linked
Plan goes to its Session, while Planning Details remains available. From a
Session started through Planning, **Planning Details** opens its original Plan
and advisory context. A deleted Plan or one awaiting synchronized evidence
can appear as unavailable. Independent offline starts keep both Sessions and
expose both links. **Plan Again** creates an independent undated Plan at the
same pinned yield and version with fresh readiness and shopping decisions.

Pending Starts retain their exact Session and operation identities, start time,
pinned choices, and component ratios across closing Planning and relaunch.
Unreadable local delivery data stays in place and blocks the attempt. Reset
clears the active Kitchen's scoped delivery records and retires open prompts.

## Undo and Redo

Readiness, missing amounts, purchases, corrections, dates, version/yield edits,
cancellation, and deletion add deliberate groups to the initiating scene's
existing native Undo timeline. Text entry uses the text control's native Undo
until committed. Undo and Redo append causal planning evidence. They neither
erase purchase records nor edit a Cooking Session. An inverse refuses
intervening changes that would overwrite affected evidence, including competing
offline choices. When the evidence is conclusive, an independent ingredient
edit does not prevent Undo of an unrelated readiness choice.

Undo Create may hide only the unchanged Plan it created. Once that Plan has
acquired readiness work, purchases, or a linked Session, the cook must cancel
or delete it explicitly. Undo Delete restores the same Plan only while its
observed deletion is still eligible. It does not restore a different Recipe
or Session. Start, Finish, and explicit purchase conflict resolution do not
enter planning history.

## Persistence and concurrent edits

V8 adds only `PlannedCookEvidenceRecord`. The managed SwiftData store moves
immutable, versioned envelopes through the existing private CloudKit transport.
Scalar Kitchen, Plan, Recipe, and operation identities are independent of
physical record identities. The payload carries observed causal heads. Exact
operation retries coalesce, changed reuse is rejected, and partially delivered
operations wait for their ancestors. A Recipe's retained payload remains
protected while Plan evidence refers to it.

Competing readiness decisions are shown per ingredient until the cook makes an
explicit choice. Unlike concurrent choices do not contribute to shopping, and
other ingredients remain usable. Concurrent purchases are preserved rather than
silently counted together. The cook may correct a duplicate or explicitly
accept the overlapping purchases together. Deliberate later purchases may
accumulate. Concurrent version/yield changes require an explicit pin, and
competing dates require an explicit date decision. No clock breaks a tie.

## Scope

[The delivery stack](https://github.com/ctwelve/KitchenMemory/issues/198)
separates manual readiness and shopping, Session handoff and Plan Again, and
planning Undo. Pantry observations, normalized ingredient matching, aggregation,
substitutions, advance preparation and weekly scheduling are future work.
