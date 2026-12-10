# Product workflows

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

These are exploratory extensions to the [product doctrine](product-doctrine.md).
Use [current contracts](README.md#product-contracts) for implemented behavior.

## Add a recipe

Manual entry and [web or file import](web-import.md) share the recoverable
Recipe Editing Draft. New acquisition paths should reuse its review, provenance
and publication rules.

### Smart suggestions

While an ingredient is entered, the app may suggest:

- Existing kitchen ingredients and aliases.
- Common units and container descriptions.
- Recently or frequently used ingredients.
- Likely parsing of quantity, unit, ingredient, and preparation.
- Duplicate or near-duplicate ingredient concepts.
- Section names inferred from surrounding rows.
- Pantry presence, shown as context rather than an editing constraint.

Suggestions should prefer deterministic local information first. Search indexes,
Natural Language/Vision frameworks, local models, or remote assistants may add
value later, but none should become necessary to enter or read a recipe.

Any assisted change must be visible, reversible, and distinguishable from the
user's original text. The product should use “AI” only where it removes work or
recovers information—not as a label for ordinary autocomplete and search.

### Subscribe via RSS, Atom, or JSON Feed

A feed is a stream of acquisition candidates, not automatically a trusted recipe
database.

```text
Feed subscription
 → poll or refresh
 → discover new entries
 → identify likely recipe URLs or embedded recipe data
 → deduplicate by stable source identity/content digest
 → place candidates in an inbox
 → import selected recipes through the URL pipeline
```

Potential subscription policies:

- Show all new candidates.
- Automatically draft likely recipes.
- Automatically save only when rules and confidence permit it.
- Ignore entries matching user-defined filters.

The initial feed support can simply surface linked recipes. Directly importing
embedded feed content and JSON Feed attachments is a later enhancement. A failed
or changed feed must not damage recipes already saved from it.

### Scan a recipe card

The aspirational scan workflow uses the phone camera, photo library, scanner, or
Mac file import:

```text
Capture images
 → detect/crop card or page
 → correct perspective and improve readability
 → recognize text and layout
 → preserve original images
 → infer recipe fields, sections, ingredients, and steps
 → produce a reviewable draft with confidence and diagnostics
```

Handwriting, stains, unusual layouts, front/back cards, marginal notes, and
abbreviations make this intrinsically uncertain. The original scan is therefore
part of the source capture, and transcription creates a draft rather than a
recipe silently committed to the library.

The pipeline should allow layers:

1. On-device Vision text recognition when adequate.
2. Deterministic recipe parsing and layout rules.
3. Optional local or remote model assistance for ambiguous structure.
4. Human review focused on uncertain regions.

See [batch scanning and automation](apple-platform.md#recipe-card-batch-workflow).

## Find recipes

[Smart Folders](recipe-library-organization.md#smart-folders) already save
library searches. Cooking history and pantry observations could support
questions such as “Which weeknight dinners have we not cooked in six months
and could probably make from the pantry?”

## Schema.org compatibility

The app aims to round-trip the meaningful `Recipe` model rather than implement
only the fields needed by the first UI.

That means:

- Decode the legal text, object, array, and sectioned shapes used by Schema.org.
- Preserve the complete imported Recipe JSON-LD source.
- Map recipe-specific metadata including ingredients, instructions, yield,
  timings, nutrition, cuisine, category, diet, media, author, ratings, and source.
- Preserve unmapped properties so a future app version can interpret them.
- Distinguish publisher ratings/reviews from this household's cooking sessions
  and opinions.
- Eventually export standards-compliant JSON-LD without pretending that every
  private app feature has a Schema.org equivalent.

“Full support” does not require exposing every inherited `CreativeWork` property
in the initial editor. It means imports are lossless at the source boundary and
the domain can evolve without needing to re-fetch or discard source information.

## Plan and cook

[Planned Cooks](planned-cooks.md) already support manual readiness, separate
shopping requests and purchases, and a link to the resulting Session. Future
[pantry suggestions](fuzzy-pantry.md) could let a person correct an observation
while adding a missing ingredient to shopping. Thawing or marinating belongs
to advance preparation, separate from deciding what to buy.

[Cooking Sessions](cooking-sessions.md) own the actual cook. Video, hands-free
input and family responses would need their own consent and retention rules.

### Notes, reviews, and family reactions

The app should distinguish several forms of response:

```text
Cooking note
  factual or personal observation from this session

Session review
  the cook's assessment of this attempt

Recipe rating
  a household member's longer-lived opinion of the recipe

Comment / reaction
  a family response to a session, note, photograph, or recipe
```

A spectacular failure can therefore be documented, laughed about, and learned
from without lowering an imported publisher rating or rewriting the recipe.

Family comments and reactions imply identity, notifications, permissions, and
moderation/deletion behavior even in a trusted household. Those concerns belong
in the collaboration design rather than being treated as strings on a recipe.

A future Finish summary could offer pantry corrections or a shareable account
of the cook. Neither should be required to Finish.
