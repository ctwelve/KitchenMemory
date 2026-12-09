# Qualifying a locale expansion

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

This implementation and review packet serves
[#296](https://github.com/ctwelve/KitchenMemory/issues/296) and the four approved
slices [#297](https://github.com/ctwelve/KitchenMemory/issues/297),
[#298](https://github.com/ctwelve/KitchenMemory/issues/298),
[#299](https://github.com/ctwelve/KitchenMemory/issues/299), and
[#300](https://github.com/ctwelve/KitchenMemory/issues/300).
All four candidates are enabled for development. Maintainer sign-off remains open at [#205](https://github.com/ctwelve/KitchenMemory/issues/205).
Locale-authentic Recipe curation is separate in
[#127](https://github.com/ctwelve/KitchenMemory/issues/127).

## Implementation evidence, December 2026

The app now packages ten interface locales and thirty authored editions across
three sample families. Each new edition retains its family identifier and has
its own Recipe identity. Existing installations keep their chosen edition.
Each candidate includes localized launch text, product metadata and Credits.
The permission explanation for Session photography is localized too.

Independent review compared source meaning, named operands, and the context in
which lifecycle actions appear. Corrections included the following.

| Candidate | Meaning preserved in review |
| --- | --- |
| Brazilian Portuguese | Corrected the Metric definition control and its notice. Sample removal names Deleted Items. Retained the rice cooker cup, folding instructions and the literal stick of butter. |
| Japanese | Cancel returns from the pending Finish dialog. Finish remains final. A later deletion keeps the Session in Deleted Items. Restored exact water depth, residual frying, powdered paprika, and explicit Worcestershire wording. |
| Spanish for Spain | Kept authored US measures distinct from regional display and retained the meaning of retrying the same note. The million form uses “de segundos”. |
| French for France | Preserved the authored measurements, reviewed lifecycle and recovery language separately from Canadian French, and checked “de secondes” with narrow grouping spaces. |

The packaged formatter tests cover 0, 1, 2 and one million seconds. Japanese
uses only the other branch. Brazilian Portuguese uses an invariant duration
label and a localized count. Independent review covered the candidate
inventories available at review time. Later feature copy still needs final
language review. Signed device walkthroughs, accessibility and maintainer
acceptance remain open.

## Pinned starting inventory

The implementation started at `b36c3f63a2a017a59bad9fc5f0007971008134fb`.
The baseline has 552 interface keys (eight plurals), three Info.plist keys,
three launch-screen labels per locale, six Credits documents, and a sample
manifest with three families and 18 authored editions. The six enabled locales
are `en-US`, `en-GB`, `es-MX`, `fr-CA`, `de-DE`, and `it-IT`.
Recount after other features and locales integrate. The source of truth is
[LocalizationContract.json](../Configurations/LocalizationContract.json), not
these starting counts or the planning inventory from
[the research](research/global-language-expansion.md).

Keep four choices distinct. Apple matches the app's packaged UI translations
against language preferences. Formatting can use a different region, for example
French text with US digit grouping. Authored Recipe language is durable evidence.
The ingredient parser can retain an exact line without being able to structure
its vocabulary or quantity.

## Resource and count checks

Enable a locale with complete interface and metadata catalogs, a product-name
decision, launch strings, Credits, and one edition in every sample family.
The repository guard and hosted tests read the same shipping inventory. The
four expansion sets in `integerPlurals` are also used by the enabled candidates.
Validate each locale's cardinal **nonnegative integer** categories rather than
the source language's shape. Device branches and declared substitution
metadata must still match. Across plural branches, retain operand positions,
names, types and multiplicity. A new operand type, fractional plural domain,
or variation axis needs fixtures and compiler evidence.

The category reference is [Unicode CLDR 48](https://www.unicode.org/cldr/charts/48/supplemental/language_plural_rules.html).
In the integer domain, 0 and 1 use `one` in fr-CA, fr-FR and pt-BR. Spanish,
Italian, French and Brazilian Portuguese require `many` for a full million,
whereas Japanese uses only `other`. The category does not determine what
preposition reads naturally. Review the full message with the number in place.
The research's [C9 disposition](research/global-language-expansion.md#c9-preserve-category-structure-while-fixing-numeric-copy-carefully)
explains why a neutral count label can simplify review.

Run `ruby Tools/Tests/check_localization_test.rb` and
`ruby Tools/check-localization.rb`. The deterministic fixtures cover a valid
Japanese other-only entry, nested substitutions, missing and unexpected
categories, operand name/position/type/multiplicity changes, malformed
metadata, and incomplete values. Hosted tests walk compiled output at 0, 1,
2 and 1,000,000, including exact in-context million wording. The explicit
test locale must be set on `LocalizedStringResource` before resolving it.
The distinct `String(localized: ..., bundle: ..., locale: ...)` overload used
the process language for text while accepting a different formatting locale
in a standalone probe on macOS 27.2.1.

The standalone compiler run verified all 192 shipped count cases using
the current catalog: eight keys, six locales and four values. A separate
synthetic catalog compiled and rendered Japanese other-only at all four
counts, plus the `many` marker in the Portuguese, Spanish, Italian, and
French test localizations. These probes were not signed app launches.

## Native UI and authored samples

Use Apple matching for the UI and en-US as the development localization.
Test preference lists with an unsupported language first, switch the order of
two supported languages, request a supported language with an unshipped
region, and try no matching language. Verify actual packaged resources and
report which translation the process selects. Do not impose an arbitrary
French regional order on Apple when both are installed.

Sample matching is an independent contract. In preference order try an exact
canonical tag, then the designated same-language edition. Only when no listed
preference yields an edition does selection fall back to exactly en-US.

| Language | Designated edition, if packaged |
| --- | --- |
| English | en-US |
| German | de-DE |
| Spanish | es-MX |
| French | fr-CA |
| Italian | it-IT |
| Japanese | ja-JP |
| Portuguese | pt-BR |

Manifest order has no effect. Exact fr-FR or es-ES beats the regional default
once packaged. An absent designated edition is not permission to use another
variant by chance or cross an unreviewed script boundary. Preferences change
future selection only. Opening the library under a different preference must
retain installed Recipe IDs, immutable Revisions, wording, quantities, units
and user organization names.

### Sample packaging comparison

On macOS 27.2.1 (26B131), `actool` built the existing sample assets into a
disposable Mac resource bundle. All six Tuna Noodle Hotdish editions
(family `F0010000-0000-4000-8000-000000000001`) were also copied to ordinary
`Recipes/TunaNoodleHotdish-<tag>.plist` bundle files. The manifest identified
all six editions and their Recipe IDs. `NSDataAsset(name:bundle:)` resolved
the original and rebuilt data assets, while
`Bundle.url(forResource:withExtension:subdirectory:)` resolved the equally
tagged plain files. All six plain and data-set payloads were byte-identical,
including the edited proof variant. The three shared photographs still
resolved by catalog asset name.

The fr-CA proof edit changed “riche en saveurs” to the shorter “savoureux”
modifier. Review checked that it described the same dish, peas, croutons, and
buttered crackers without changing an ingredient or method. A parsed
before/after comparison changed precisely `revision.summary`, leaving
provenance, all ingredient wording, quantities, units, immutable identifiers,
and accessibility descriptions intact. This was a disposable edit and not a
published correction. A genuine correction follows ordinary version and
immutable identity policy rather than editing an already published Revision.

| Question | Data sets today | Ordinary files in the probe |
| --- | --- | --- |
| Translation review | One tagged plist plus the data-set directory and metadata | One tagged plist per edition, directly readable and diffable |
| Completeness | Check manifest name, tag, identity and decoded asset | Check manifest path, tag, identity and decoded file |
| App lookup | Explicit AppKit/UIKit data asset name | Explicit bundle-relative file name. Verify layout on both platforms |
| Installed data | Materializes ordinary immutable Recipe records | Same results when bytes and identities match. No installed rewrite needed |
| Shared images | Catalog identity and image asset optimization | Leave photos in the image catalog and translated labels in the Recipe |

Retain data sets for the locale slices unless the maintainer separately
approves migration. Plain files are simpler to edit and review, but the
existing lookup works and shifting packaging is not necessary for expansion.
If approved, preserve manifest family mapping, canonical tags, provenance and
immutable variant identities. Verify signed Mac and iPhone products actually
carry the plain files. Keep shared photography in image assets. This probe
changed no shipping resources or installed content and does not substitute
for platform packaging acceptance after a migration.

To repeat the resource experiment, use two disposable bundles with distinct
bundle identifiers so AppKit does not reuse cached catalog lookups. Build
the original and edited asset catalogs with the same `actool` settings. Copy
the tagged plists into the first bundle's `Recipes` directory and apply the
one edit to its copy and the second asset catalog. Compare actual lookup bytes,
then compare the parsed original and edited plists, removing only the approved
summary change from the comparison. Resolve the shared image names separately.

## Review packet for each locale

Pin the candidate revision and live inventory. Send the translator and
independent reviewer each semantic key or Recipe section, its complete
source, surface and layout context, action consequences, and operand examples.
Record the generator and reviewer, source revision, concrete findings,
corrections, and remaining limits. Use the
[independent review](research/global-language-independent-review.md) and
[dispositions](research/global-language-expansion.md#independent-review-and-revision-dispositions)
as examples of defects to find, not approved production translations.

| Context | Keep invariant |
| --- | --- |
| Recipe, Recipe Revision, draft | Durable Recipe, saved historical state, and unsaved work are distinct |
| Cooking Session, Resume, Finish | Resume continues the same Session. Finish deliberately closes it and is not a Pause |
| Entry, Outcome, Retry | An Entry records an observation. An Outcome is a distinct assessment. Retry attempts to save the same note, never the separate draft, and does not promise success |
| Ingredient, yield, unit, scale | Retain authored amounts, ranges, optionality, methods, and uncertainty. Scaling is explicit, not unit conversion or translation |
| Sample removal and Recovery | Only eligible untouched sample content may be removed. Changed copies and recoverable work do not disappear |
| Dynamic title, count and accessibility | Titles remain authored and operands keep roles. Review counters, full-digit numbers, and matched spoken action and object |

| Slice | Locale-specific acceptance case |
| --- | --- |
| pt-BR | Try `pt-PT` and a two-language preference list. Check 0/1/million wording, culinary terms, recovery copy, and independent numerical formatting |
| ja-JP | Verify only `other` at 0/1/2/million, Japanese counters and speech, CJK wrapping, mixed-script titles, Latin units, and Retry wording |
| es-ES | Compare culinary/register wording with es-MX, test exact es-ES and default es-MX under es-AR, and read the full million count in context |
| fr-FR | Compare cooking/scaling vocabulary with fr-CA, test exact fr-FR and default fr-CA under fr-BE, and retain French UI text with US digit grouping |

Use compact iPhone and regular Mac builds, larger text, native entry, and
relevant VoiceOver labels. Record platform, OS, build, actual preferences,
observations, and omissions. Use the [Xcode workflow](agents/xcode.md) for
signed hosted tests. Resource checks do not establish layout or spoken quality.

Use an intentionally unrecognized ingredient line, such as
`約２つまみの山椒（香りを見ながら）` with a full-width 2, alongside a known
structured quantity. Edit via the ordinary text control, Save, reopen and
begin cooking. Unrecognized structure may remain absent, but exact wording,
authored quantities and units, editability and cooking usefulness must
survive. Repeat with a locale-specific unfamiliar term and a different format
region and record what stayed unstructured. UI translation does not imply
complete ingredient-language recognition.
