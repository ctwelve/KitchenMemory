# Delivered import request identity

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Evaluated 2026-12-10 for [#334](https://github.com/ctwelve/KitchenMemory/issues/334).
- Keep request comparison in KitchenKit, alongside the receipt and frozen first Save.

## Comparison

The app previously built a fingerprint from the URL, automatic Save mode,
Folder identity, Tag membership and delivery origin. It supplied that
fingerprint to KitchenKit for receipt lookup, candidate retention and automatic
publication. The app's in-flight comparison used the app request value.

In the trial, the app supplies a typed `RecipeURLImportRequest` and continues to
own authentication, owner revalidation, cancellation, in-flight coordination,
destination preferences and navigation. The request UUID identifies a
deliberate delivery. KitchenKit compares the request inputs for in-flight
joining and generates the same version 1 receipt fingerprint as before. Tag
membership is unordered. Each other input must match exactly for a retained
UUID. Using the same request value for publication also binds explicit
organization to the request that was retained.

The app supplies the current Safari destination preference when the first
eligible Save is prepared. Once the Save freezes, its Recipe identity, command,
organization batch and placement are reused on retry, even after relaunch
and a preference change. A receipt still in review may have no frozen Save
or placement. A fresh UUID admits a separate request for the same URL.
Candidate disposal leaves the receipt available for matching.

## Evidence

- `RecipeDeliveredImportIdentityTests` reopens version 1 receipts for both delivery
  origins and checks each changed input and Tag reordering before and after
  reopening. `RecipeDeliveredImportTests` covers review-only, incomplete,
  ambiguous and discarded candidates through a disposable draft store. The
  failure test interrupts Save acceptance after freezing the command and
  placement. It then reopens the store and recovers the same Recipe and
  Revision with a changed destination preference.
- The hosted `RecipeIntegrationActionsTests` exercises the Safari adapter
  with a disposable draft store and a controlled fetch. It retries through
  the original action and through a reconstructed app model, rejects a
  Shortcut using the same retained UUID, and uses the new preference for a
  fresh UUID. The hosted owner test retires and restores validation during
  a suspended fetch and checks that no receipt, draft or Recipe is created.

These tests exercise app delivery directly. Signed Safari handoff remains
part of [#314](https://github.com/ctwelve/KitchenMemory/issues/314).
