# Recipe domain model

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->


This is the conceptual domain model, not a persistence schema. The implemented
recipe foundation follows these names and ownership boundaries. Pantry and
planning remain future direction; implemented [Cooking Sessions](cooking-sessions.md)
have their own evidence contract.

## Design goals

- Represent common web recipes without flattening sections or steps.
- Preserve all imported text even when parsing is incomplete.
- Support exact, fractional, ranged, approximate, and absent quantities.
- Separate an ingredient concept from the way it appears in one recipe.
- Make serving scaling predictable.
- Leave a clean seam for future pantry matching.

## Aggregate

```text
Kitchen
└── Recipe
    └── RecipeRevision[]
        ├── RecipeSource?
        ├── RecipeSourceCapture?
        ├── RecipeYield?
        ├── RecipeMedia[]
        ├── EquipmentItem[]
        ├── IngredientSection[]
        │   └── RecipeIngredient[]
        │       └── QuantityExpression?
        └── InstructionSection[]
            └── InstructionStep[]
```

## Entities and values

### Kitchen

The collaboration boundary. Recipes belong to a kitchen rather than directly to
one user. Membership and synchronization are intentionally outside this first
model.

### Recipe

| Field | Meaning |
| --- | --- |
| `id` | Stable application identity |
| `kitchenID` | Owning Kitchen identity |
| `currentRevisionID` | V4 compatibility pointer; the accepted V5 model derives current presentation from immutable Recipe Selection evidence |

### RecipeRevision

An immutable authored version of one recipe. Editing appends a new revision; an
explicit Recipe Selection chooses the Revision presented as current without
overwriting history. The accepted authority and migration contract is
[Recipe authority V5](recipe-authority-v5-schema.md). Repository commands and projections implement this authority; the mutable
pointer remains compatibility data and does not decide the current Revision.

| Field | Meaning |
| --- | --- |
| `id` | Stable revision identity |
| `recipeID` | Owning Recipe identity |
| `revisionNumber` | Person-visible sequence within the Recipe |
| `title` | Display title |
| `summary` | Optional summary |
| `authorName` | Human-readable attribution |
| `source` | Provenance for imported or transcribed material |
| `sourceCapture` | Bounded immutable evidence retained from import |
| `contentLanguage` | Optional BCP 47 authored-language tag; existing content may be unknown |
| `recipeYield` | What the base recipe produces |
| `attributedClaims` | Optional supplied nutrition and dietary wording, stated basis, and claim-level attribution |
| `prepDuration` | Active preparation time, when known |
| `cookDuration` | Cooking time, when known |
| `totalDuration` | Published total, which need not equal prep + cook |
| `cuisines` | Publisher/user classifications |
| `categories` | Course or recipe type |
| `keywords` | Other descriptive tags |
| `media` | Locally managed or remote media references |
| `equipment` | Ordered tools named by the authored recipe |
| `ingredientSections` | Ordered ingredient groups |
| `instructionSections` | Ordered instruction groups |
| `components` | Ordered Recipe Component Links, each pinning one exact Revision |

Durations should be stored as semantic durations rather than formatted strings.
The imported spelling may additionally remain in the source snapshot.

### Attributed Recipe claims

A nutrition or dietary statement is retained as attributed wording, with any
stated serving basis and the source that supplied it. Missing claims never
imply an assessment, and a missing basis does not mean “per serving.” A
correction is a cook-authored statement with its own optional name. The
author's original wording and provenance remain in earlier Revisions and the
unchanged source capture.

Ingredient, authored yield, and component pin changes retain the claim but
expose a review state. Review includes the ordered pinned Recipe and Revision
identities, required amounts, and chosen multipliers. An edit to a component's
current Revision does not affect a parent until the parent selects that new
pin. A cook can explicitly reaffirm the same wording, correct it, or remove
it through ordinary draft history. Undo and Redo preserve the exact prior
statement and applicability context. An affirmation does not verify the
statement medically or infer anyone's dietary suitability. Kitchen Memory
does not calculate nutrient totals or propagate claims into scaled results.

The authority codec commits optional claims, and SwiftData stores them in a
dedicated optional Revision field. A no-claims Revision keeps its canonical
encoded shape. The physical development-store schema changed, and older clients
are not guaranteed to open that store or understand a claim-bearing Revision.

### Recipe Component Links

A component is a local, explicit attachment of an independently maintained
Recipe. Each occurrence has its own identity and pins a Kitchen-owned Recipe ID
and exact Revision ID. Links carry the amount as written, optional structured
quantity, optional intentionally chosen multiplier, and optional placement among
the parent ingredient and instruction groups. A version update changes only the
chosen pin and is an undoable Draft gesture. Ordinary editing and reading never
substitute the component's current Revision for the pinned one.

Local Save validates all required pins and rejects cycles by stable Recipe
identity, even when an older Revision would close the loop. Nested and repeated
uses have separate occurrence paths. Traversal reads only locally retained
authority and caps depth, expanded occurrences, authored rows, and encoded
payload. Same-unit explicit positive amounts and yields compose as exact ratios.
Mixed or unspecified units, ranges, and free-form wording alone do not imply a
ratio. Ambiguous scale can be retained as authored content, but Start requires
an explicit usable amount or multiplier for each occurrence before capture.
Unavailable component content does not make the ordinary parent Recipe unreadable.

A capture must be self-contained before ordinary or planned Start can accept a
linked Recipe. A missing payload leaves the parent readable and blocks Start.
Each occurrence owns its snapshot targets, choice groups and multiplier.
The same pinned Recipe used twice can have different choices and quantities.
A retry retains its original selection and explicitly approved multipliers.

Import review can propose explicitly
typed Recipe references under `hasPart` in the selected captured JSON-LD object.
Only structurally allowed HTTPS destinations are offered, without fetching.
Choosing a proposal prefills the ordinary URL import. Fetch, candidate review,
and Save are separate actions. No pin is made automatically. The cook can
return to the retained parent Draft and attach the exact local Revision.
Generic hyperlinks, untyped references, same-document IDs, and prose are not
component proposals. Unknown captured source remains intact.

The development schema stores links in an optional binary
`RecipeRevisionRecord.componentsData` scalar. Empty link lists are omitted from
canonical Revision encoding so unrelated payload identities are unchanged. This
is a pre-1.0 scalar schema adjustment, not a deployed store migration.

### RecipeSource

```text
kind: original | webpage | book | person | imported
title?
authorName?
publisherName?
canonicalURL?
```

Imported revisions may additionally retain a `RecipeSourceCapture`. The current
capture records one bounded JSON-LD block, its final source URL, capture time,
media type, and the selected candidate coordinates. Its opaque payload is not
the live recipe; it is evidence that lets a future importer reinterpret the
source without refetching the webpage.

### Yield

A recipe may produce servings, pieces, loaves, volume, or free-form output.

```text
quantity: QuantityExpression?
unitText: String?          // servings, cookies, loaves
originalText: String       // e.g. "4 to 6 servings"
```

Scaling uses a chosen numeric basis when one exists. A ranged yield must retain
its range and expose which value is being used for scaling.

### IngredientSection

An ordered group such as “For the crust” or “Sauce.” A recipe with no explicit
groups still contains one untitled section. Sections prevent importers from
smuggling headings into ingredient rows.

### RecipeIngredient

This is the ingredient **as used by this recipe**, not the canonical food.

| Field | Meaning |
| --- | --- |
| `originalText` | Untouched imported or entered line |
| `presentationMode` | Whether to show structured, original, or custom text |
| `customDisplayText` | Optional explicit presentation override |
| `quantity` | Parsed quantity expression, if any |
| `unitText` | Parsed or selected recipe-unit wording, if any |
| `package` | Optional structured package quantity and unit wording |
| `ingredientText` | Parsed name before/without resolution |
| `preparation` | “finely chopped,” “divided,” “at room temperature” |
| `note` | Other authored guidance retained with the row |
| `isOptional` | Whether the line describes an optional ingredient |
| `alternative` | Optional choose-one group identity and an explicit default flag |
| `scalingBehavior` | linear, fixed, or manual-review |
| `parseState` | unparsed, parsed, reviewed, or edited |

Both `originalText` and structured fields are necessary. For example:

```text
originalText:    "1 (28-ounce) can whole tomatoes, crushed by hand"
quantity:        exact(1)
unit:            can
ingredientText:  whole tomatoes
preparation:     crushed by hand
```

The normal ingredient presentation is computed from the structured fields.
When those fields are incomplete it falls back to `originalText`. A person may
explicitly choose the original wording or a custom override, but computed text
is not persisted separately where it could drift out of sync.

The package size is meaningful but does not fit cleanly into a single quantity
and unit. `PackageDescription` represents it without blocking
the first implementation.

### Ingredient alternatives

An author may group two or more ingredient rows. Each option retains its
own stable row identity, wording, package, quantity and scaling behavior.
A group with no unambiguous default needs an explicit choice. A lone remaining
row behaves as an ordinary ingredient. The draft operation compares the
members and preferred identity before Undo, leaving unrelated edits intact.

Import recognizes only the explicit `IngredientAlternatives` extension in
`recipeIngredient`, with a `oneOf` list of nonblank strings and an optional
zero-based `defaultIndex`. A sentence containing “or” stays one authored line.
The original document remains available as captured evidence. Membership is
an optional scalar on the pre-1.0 ingredient record. A Plan and a Session
each own their [working choices](planned-cooks.md) separately.

### Ingredient text reconciliation

`IngredientTextReconciliation` applies completed source lines to one existing
IngredientSection. Callers carry each existing line’s stable ingredient identity
through text edits; new pasted lines have no identity. Unchanged identified lines
preserve the complete ingredient value. Reconciliation never guesses identity
from wording or position, so insertion plus editing cannot transfer precision
to an unrelated row. Duplicate or unknown identities receive fresh IDs.
The section identity and title are retained. Removed lines are explicit draft
edits, not changes to maintained Recipe history.

An automatic row can receive a new interpretation. A row with reviewed/edited
state, explicit presentation or advanced fields retains those fields while its
authored source changes. A separate Codable conflict proposes the new parsed
quantity, unit, package, ingredient and preparation for explicit acceptance.
Notes, optionality, scaling behavior and custom display survive even acceptance.
Unresolved proposals never block saving retained precision and authored wording,
whether in the device-local draft or a published Revision. Replacing precise
details requires explicit acceptance. The native editing draft presents that choice;
neither the parser nor reconciliation publishes a Revision.

### Future Ingredient seam

A later pantry slice may add a kitchen-scoped normalized concept such as “whole
tomatoes” or “unsalted butter.” It is deliberately not a commercial product and
not a pantry record. The implemented recipe row currently retains
`ingredientText`; it does not yet carry this reference.

```text
id
preferredName
aliases[]
```

Normalization should be reversible and user-controlled. “Cilantro” and
“coriander leaves” may be aliases; “coriander seed” is a different ingredient.

### QuantityExpression

Quantities are values, not floating-point numbers.

```text
none                         // salt to taste
exact(3/4)
range(2, 3)
approximate(2)
text("one generous handful")
```

Exact numeric values should use rational or decimal arithmetic. Fractions must
round-trip cleanly; `1/3` must not become `0.333333` in the editor.

### Future Unit seam

A later normalization slice may give a recipe unit stable identity, a preferred
label, aliases, and a dimension where known. The implemented recipe row stores
authored `unitText`, which remains lossless without claiming that normalization
has occurred.

```text
id
name             // tablespoon
symbol           // tbsp
dimension?       // mass, volume, count, length, temperature
```

Conversions are only valid within compatible dimensions. Volume-to-mass
conversion belongs to ingredient-specific knowledge and is out of scope here.
Container units such as “can,” “package,” and “bunch” are valid even when their
physical size is unknown.

### InstructionSection and InstructionStep

Instructions retain hierarchy found in `HowToSection`/`HowToStep`.

```text
InstructionSection
  title?
  steps[]

InstructionStep
  name?
  text
  duration?
  temperature?
```

Steps do not initially require explicit links to ingredients. That feature can
be added after real imports establish whether automatic association is useful.

## Scaling rules

- Exact and ranged numeric quantities scale linearly by default.
- Text quantities remain unchanged.
- A fixed quantity remains unchanged when servings change.
- An ingredient marked `manual-review` displays its base amount plus a warning.
- Display rounding is a presentation policy and must not modify stored values.
- Preparation text never participates in arithmetic.

## Future pantry seam

The recipe model connects to the pantry through `Ingredient`, not by matching
display strings or recipe rows directly.

```text
RecipeIngredient → Ingredient ← PantryItem → PantryHolding[]
```

The pantry side is explored in `fuzzy-pantry.md`. One `PantryItem` may contain
multiple holdings, each with exact, approximate, qualitative, presence-only, or
unknown knowledge. Recipe work should preserve this seam without prematurely
forcing those concepts into its persistence schema.

Cooking progress and Session Entries are similarly Session-specific rather than
properties of `Recipe`; see `cooking-sessions.md`.

Readiness and meal planning connect a particular recipe revision and yield to
pantry evidence through `PlannedCook`; see `planned-cooks.md`. This preserves the
distinction between recipe requirements, intended decisions for one cook, and
what actually occurs in its cooking session.

## Invariants

1. Every ingredient row retains meaningful display text.
2. Parsing failure never prevents saving or cooking a recipe.
3. Imported provenance is distinguishable from user-authored content.
4. Section and row order are stable and user-controlled.
5. Normalization never silently rewrites the original text.
6. Scaling never fabricates a numeric interpretation for a textual quantity.

### Simple-editor text drafts

The optional `RecipeEditSession.ingredientText` document retains native text line
identity, pending interpretation, IngredientSection headings and unresolved
precision proposals. Its derived sections use the same Ingredient identities as
advanced editing; switching presentation is not a publication. Rebuilding from
structured changes retains proposals for untouched rows and respects explicit
adjustments. Publication completes pending interpretation and retains existing
precision when proposals remain unresolved. This text bookkeeping is device-local
and excluded from `RecipeDraft` and `RecipeRevision` content; historical SwiftData
schemas are unchanged.
