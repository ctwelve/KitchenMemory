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

## Language and region

See the [current inventory](localization-architecture.md#supported-locales)
and [earlier packaging comparison](history.md#completed-feature-checks).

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
The [language study](research/global-language-expansion.md) links the original
count example and the reviewer's correction.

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

## Review packet for each locale

Pin the candidate revision and live inventory. Send the translator and
independent reviewer each semantic key or Recipe section, its complete
source, surface and layout context, action consequences, and operand examples.
Record the generator and reviewer, source revision, concrete findings,
corrections, and remaining limits. Use the [review rubric](research/global-language-expansion.md#repeatable-acceptance-rubric).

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
