# Global language support and review

<!-- Kitchen Memory; Copyright © 2026 the Kitchen Memory contributors; SPDX-License-Identifier: MIT -->

[Development locales](../localization-architecture.md#supported-locales) and
[qualification](../localization-expansion-qualification.md) supersede the original
selection proposal. [#205](https://github.com/ctwelve/KitchenMemory/issues/205) tracks acceptance.

The [October study](https://github.com/ctwelve/KitchenMemory/blob/b36c3f63a2a017a59bad9fc5f0007971008134fb/docs/research/global-language-expansion.md) preserves the original roster, translation corpus
and later-wave probes. Read the [independent review](https://github.com/ctwelve/KitchenMemory/blob/b36c3f63a2a017a59bad9fc5f0007971008134fb/docs/research/global-language-independent-review.md)
with the [revision dispositions](https://github.com/ctwelve/KitchenMemory/blob/b36c3f63a2a017a59bad9fc5f0007971008134fb/docs/research/global-language-expansion.md#independent-review-and-revision-dispositions),
including the [C9 count example](https://github.com/ctwelve/KitchenMemory/blob/b36c3f63a2a017a59bad9fc5f0007971008134fb/docs/research/global-language-expansion.md#c9-preserve-category-structure-while-fixing-numeric-copy-carefully).
These examples were research inputs, never approved translations.

## Repeatable acceptance rubric

Use one rubric for all locales. A locale advances only when each applicable row has evidence or an explicit candidate-specific acceptance of a limitation; no historical alpha waiver is inherited. Unresolved lifecycle, preservation, quantity/negation or named-operand defects are blocking and cannot be accepted as routine limitations. Native/layout deferrals must retain the named release-tier scope and remain obligations before broader acceptance.

| Area | Required result | Reject/hold examples |
| --- | --- | --- |
| Product meaning | Same action/object/lifecycle and draft/retry identity as source | Resume becomes a new cook; Retry submits both drafts; save means only cloud upload; negation lost |
| Culinary faithfulness | Quantities, ranges, approximations, optionality, authored methods and units retained | Tablespoons become milliliters; stock becomes inventory; invented temperature or certainty |
| Language and register | Independent reviewer resolves terminology, idiom, naturalness and regional scope | Unresolved glossary drift; opaque literalism; unsupported claims about a region |
| Deterministic catalog correctness | Complete resources; reviewed nonempty values; required categories; exact named operands | Missing category/resource; malformed operand; translation marked complete without review ledger |
| Native text/layout | Compact and regular products remain readable with actual selected translations, long/doubled strings and accessibility sizes | Clipped destructive/recovery actions; unreachable control; invalid CJK line breaks; combining marks detached |
| Mixed direction/numerals | RTL navigation and authored mixed-script values remain coherent; typed quantities unchanged | Reversed unit/URL/title; text digit replacement changes stored input; imposed regional format |
| Assistive presentation | Spoken labels describe actions/state and retain named top-level semantics | Unclear counters; action label has visual-only context; focus jumps; title speech drops the object |
| Resource/content separation | UI changes do not rewrite stored Recipes, sample identities or units | Locale switch mutates an installed recipe; translation treated as cultural representation |

The independent reviewer should explain the intended operation in their own words, identify omissions/additions, inspect all high-consequence actions and recovery copy, check each plural/count fixture, compare regional vocabulary, and report uncertainties rather than return a blanket “looks good.” Resolve blocking meaning/operand defects before import. Long copy or rare vocabulary can carry a recorded limitation at a proportionate unpublished-slice stage, but major/1.0 acceptance retains the project's full sign-off obligations.

Use Xcode's language/region and doubled/RTL pseudolanguage tools as engineering probes; they do not replace actual script or native-language review. [Apple preparing interfaces](https://developer.apple.com/documentation/xcode/preparing-your-interface-for-localization), [Apple testing internationalized apps](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPInternational/TestingYourInternationalApp/TestingYourInternationalApp.html). Follow the repository's signed Xcode application-test workflow; UI automation remains named top-level reachability under ADR 0007. Physical/VoiceOver/keyboard walkthrough omissions are recorded, not credited as passes.

## Ongoing correction intake

Accept language corrections through GitHub issues with locale/tag, semantic key or screen/action, app version, original/proposed wording, explanation and optional synthetic example. Avoid requesting private Recipe content or account screenshots. Reproduce under an explicit locale and context, independently review the correction and regress relevant operands/plurals/layout. Record translation revisions and review status; changed source meaning reopens affected translations. Do not silently rewrite installed recipe variants: correct future authored variants through normal version/identity policy.

Recruit eventual human locale reviewers around demonstrated audience interest and maintenance load, especially for ambiguous cooking terms, RTL speech and cultural framing. [#127](https://github.com/ctwelve/KitchenMemory/issues/127) remains the separate locale-authentic Recipe effort with provenance/license review and knowledgeable human approval. Translated UI and synthetic cooking prose do not satisfy it.

Apply `docs/release-engineering.md` unchanged: unpublished patch slices use scoped integration acceptance; minor releases accept scoped programmatic review; major/leaving-beta/1.0 preparation keeps complete localization and explicit human sign-off. LLM-assisted production is permitted by current project policy. A reviewed research PR resolves discovery; it does not complete the selected-language delivery gate, authorize release publication, or waive major-release acceptance.
