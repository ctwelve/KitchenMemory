# Product brief

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

## Product

A private, local-first recipe book that begins with one person's Apple devices
and is designed to grow into calm household collaboration around how people
actually remember what is in their kitchen.

[Planned Cooks](planned-cooks.md) connect Recipes to shopping and cooking.
[Fuzzy pantry knowledge](fuzzy-pantry.md) remains exploratory.

## Problem

Existing tools tend to optimize for one of two worlds:

- a recipe scrapbook, where ingredients are unstructured strings; or
- an inventory system, where every item must have a precise count and lifecycle.

Households live between them. A person may know there is “plenty of flour,” be
unsure whether there is enough butter, and care exactly that only one egg
remains. The system should preserve that varying level of confidence.

## Product principles

The [product doctrine](product-doctrine.md) owns the durable principles:
local-first operation, source fidelity, honest uncertainty, progressive
structure, and explicit separation of maintained intent from cooking evidence.
The Kitchen is the scope of ownership and collaboration. Before 1.0,
[KitchenKit must support sharing](adr/0026-kitchen-sharing-before-1-0.md)
independently of a complete person-facing sharing interface.

## Primary users

- A household member importing a recipe from a webpage.
- A family member entering a handwritten or inherited recipe.
- A cook scaling a recipe and following it in the kitchen.
- A shopper checking what each planned meal still needs.
- Later: a cook reviewing a pantry suggestion based on several exact and fuzzy
  holdings of the same ingredient.

## Product maturity

The [public README](../README.md) describes the download. The
[documentation map](README.md) covers current source. Earlier alpha results
are in [history](history.md).

## 1.0 success signals

Before 1.0, the product should demonstrate that a household can:

1. Import twenty recipes from varied websites without losing meaningful text.
2. Correct imperfect imports faster than re-entering the recipe.
3. Enter a family recipe that has imprecise ingredients.
4. Reliably scale the ingredients that are mathematically scalable.
5. Cook from the app without returning to the source webpage.
6. Find the intact recipe library on another device using the same iCloud
   account.

## Product risks

- Ingredient cleanup may become tedious enough that users stop importing.
- A too-normalized model may erase distinctions cooks care about.
- A too-flexible model may make aggregation and pantry matching ineffective.
- Sync may dominate the project before the cooking experience is proven.
- Copyright and attribution need careful treatment when importing third-party
  recipes; the product should default to private personal use and retain sources.
