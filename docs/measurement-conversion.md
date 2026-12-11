# Ingredient measurement conversion

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

Measurement conversion is an opt-in reading aid for Cooking Sessions. It does
not amend the Recipe Revision, Execution Snapshot, Working Scale, or Session
Facts. Device-local controls decide whether to request a conversion. The
[KitchenKit entry point](https://github.com/ctwelve/KitchenKit/blob/main/Interface/Logic/IngredientMeasurementConversion.swift)
classifies the retained measurement and returns exact input, interpreted source
and target definitions, and formatted numbers. The app owns unit labels,
approximation wording, and how the result is placed alongside the ingredient.

## Session controls and lifetime

Open **Display units** from the Active Session ingredient list in either layout.
Mass and volume begin **As written**. Select an explicit output unit for either
dimension. For a cup or spoon output, the menu also identifies its definition.
**Measurement details** opens the original and working amounts together with
the converted amount and definitions when conversion is possible. Each eligible
row can inherit the Session setting, remain as written, or select another unit.
The calculated amount occupies the ordinary quantity position on structured
rows. Original or custom display lines stay intact and carry a converted
companion amount when a substitution would lose wording. Package companions
explicitly label the amount as per package.

When an unresolved source definition blocks a selected conversion, the list
offers one clarification without blocking other rows. The regional suggestion
is not applied until chosen. Leaving the definition choice or choosing **Keep
those amounts as written** retires the notice for this Session without changing
any eligible conversions. **Display units** and the affected row's details
still offer explicit clarification. A confirmed choice remains in effect even
if the device region changes, and it never overrides an explicit source
definition.

Choices are optional fields in the existing device-local reading preferences,
keyed by Session and by the Session-owned ingredient IDs for overrides. Older
records have no conversion preferences. Navigation, Stop/Resume, and relaunch
keep the choices for this Session only. A new Session or Continuation begins
as written. The same device can read a Finished Session with its last choices,
without editing them there. No setting goes into cooking evidence, cloud
synchronization, or another device's local store.

## Scale first, convert for display

- [Authored quantities](recipe-domain-model.md#recipeingredient) retain exact
  integer ratios, ranges, wording, and parse provenance. The
  [existing Session scale](cooking-session-interface.md#scaling-and-culinary-judgement)
  supplies the exact working amount. Conversion starts from that value each
  time, or from the authored value when no working replacement applies. It
  never uses a previously rounded display as an input.
- Fixed amounts can be expressed in another unit without scaling. Manual-review
  rows are left alone. For a package, only explicitly structured contents
  convert. In `2 (6-oz.) cans tomatoes`, scaling can change the count and
  conversion can express the size of each can in grams. Neither operation
  treats the contents as the quantity of cans or multiplies the size per can.
- The [ingredient parser](localization-architecture.md#ingredient-recognition)
  still owns extraction and preserves source text. Conversion only reads
  retained structured unit and quantity fields. It does not scan the line for
  additional interpretations or replace original or custom wording. An alias
  listed here can be used in a structured unit field even if it is not in the
  import parser's smaller vocabulary.
- A known bare cup or spoon can require a source choice. Unknown units, informal
  amounts such as splash, pinch, and dash, and invalid quantities are left as
  authored without a warning or guess. Recipe language and the device's region
  are not evidence about the source. The device region only suggests an option
  for the cook to confirm. US suggests US customary, Australia suggests
  Australian, and other regions suggest metric.

## Definitions and native facilities

| Mass unit | Kilograms per unit |
| --- | ---: |
| gram | 0.001 |
| kilogram | 1 |
| avoirdupois ounce | 0.028349523125 |
| avoirdupois pound | 0.45359237 |

The exact international pound is 0.45359237 kg and one avoirdupois ounce is
1/16 of it. [NIST Handbook 130, Appendix A](https://doi.org/10.6028/NIST.HB.130-2026)
and [NIST Handbook 133, Appendix E](https://www.nist.gov/system/files/documents/2025/12/23/2026_NIST_HB133_AppendixE-20251222.pdf)
state those relationships. A liter is exactly 1,000 milliliters.

| Definition | Cup (mL) | Tablespoon (mL) | Teaspoon (mL) |
| --- | ---: | ---: | ---: |
| US customary | 236.5882365 | 14.78676478125 | 4.92892159375 |
| US nutrition labeling | 240 | 15 | 5 |
| Metric | 250 | 15 | 5 |
| Australian | 250 | 20 | 5 |

- **US customary.** [NIST Handbook 133, Appendix E](https://www.nist.gov/system/files/documents/2025/12/23/2026_NIST_HB133_AppendixE-20251222.pdf)
  defines a US gallon as 231 cubic inches or 128 US fluid ounces, a cup as
  eight fluid ounces, and a tablespoon as half a fluid ounce or three teaspoons.
  With the exact 2.54 cm inch, the gallon is 3,785.411784 mL.
- **US nutrition labeling.** [21 CFR 101.9(b)(5)(viii)](https://www.govinfo.gov/content/pkg/CFR-2024-title21-vol2/pdf/CFR-2024-title21-vol2-part101.pdf)
  defines these capacities specifically for nutrition labels. We apply the cup
  and spoon convention only when chosen or identified, not the regulation's
  separate approximations for fluid ounces or ounces of weight.
- **Metric.** [Health Canada's Canadian Nutrient File users guide, Appendix, Table 1](https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/nutrient-data/canadian-nutrient-file-compilation-canadian-food-composition-data-users-guide.html)
  documents these metric household capacities. “Metric” names this particular
  convention in the app, not a claim that all metric recipes use it.
- **Australian.** The [Australian Department of Veterans' Affairs cookbook, conversion tables](https://www.dva.gov.au/sites/default/files/files/publications/health/cookbook.pdf#page=63)
  documents the 250 mL cup, 20 mL tablespoon and 5 mL teaspoon.

Foundation `Measurement` performs the `Double` conversion. We use its native
grams, kilograms, milliliters and liters. Apple's documented
[`UnitMass`](https://developer.apple.com/documentation/foundation/unitmass)
avoirdupois coefficients are truncated, so we supply the full factors through
`UnitConverterLinear`. Apple's
[`UnitVolume`](https://developer.apple.com/documentation/foundation/unitvolume)
includes a 240 mL cup, US customary spoon approximations, and alternative metric
or imperial units. Those names alone cannot express the four coherent choices
above, so we supply separate linear coefficients for each chosen definition.
We use Foundation's numeric format style, without its measurement unit selection,
so large quantities never promote themselves to a different unit.

## Recognized unit spellings

Recognition compares a whole structured unit field of at most 64 UTF-8 bytes.
It ignores case, normalizes whitespace, and allows one trailing period. It does
not interpret single-letter `t`/`T`, `gr` (which can mean grain), fluid ounces,
or localized historical mass units such as `libra` or `livre`.

| Unit | Whole-field spellings before an optional definition |
| --- | --- |
| gram | g, gram, grams, gramme, grammes, gramo, gramos, gramm, grammi |
| kilogram | kg, kilogram, kilograms, kilogramme, kilogrammes, kilogramo, kilogramos, kilogramm, chilogrammo, chilogrammi |
| ounce | oz, ounce, ounces, avoirdupois ounce, avoirdupois ounces |
| pound | lb, lbs, pound, pounds, avoirdupois pound, avoirdupois pounds |
| milliliter | ml, milliliter, milliliters, millilitre, millilitres, mililitro, mililitros, millilitro, millilitri |
| liter | l, liter, liters, litre, litres, litro, litros, litri |
| cup | cup, cups, tasse, tasses, tassen, taza, tazas, tza, tazza, tazze |
| tablespoon | tbsp, tbs, tablespoon, tablespoons, cuillère à soupe, cuillères à soupe, c. à s., cucharada, cucharadas, cda, cdas, el, esslöffel, cucchiaio, cucchiai, cucchiaio da tavola, cucchiai da tavola |
| teaspoon | tsp, teaspoon, teaspoons, cuillère à café, cuillères à café, c. à c., cuillère à thé, cuillères à thé, c. à t., cucharadita, cucharaditas, cdta, cdtas, tl, teelöffel, cucchiaino, cucchiaini, cucchiaino da tè, cucchiaini da tè |

The exact qualifiers `US customary`, `US labeling`, `US nutrition labeling`,
`metric`, and `Australian` are recognized before an alias or in parentheses after
it. The US qualifiers also allow periods in `U.S.`. For example, `US customary
cup` and `tablespoon (Australian)` name explicit definitions. An
explicit source definition wins over a cook's Session choice for otherwise
ambiguous source units. The destination cup or spoon always needs its own
definition. An unchanged unit with the same conversion factor keeps the
original amount and formatting.

## Numeric display and limits

All ordinary converted results round to three significant digits, with no
trailing fractional zeros and decimal notation in the requested locale. The
app presents one approximation indicator for authored approximation, visible
rounding, or both. Binary noise is not treated as visible rounding. Both range
endpoints remain, including authored equal endpoints. The formatter adds digits
as needed to preserve a positive amount and not collapse distinct endpoints.
If endpoints are so close that ordinary `Double` arithmetic cannot distinguish
them, the entire range stays in its retained representation, without implying
that the endpoints are equal.

Conversion does not support density or mass-to-volume inference, temperatures,
ambiguous regional conventions outside the table, Recipe-reader preferences,
or permanently edited replacement quantities. Selection and formatting do not
write data back to any of the retained exact quantities.
