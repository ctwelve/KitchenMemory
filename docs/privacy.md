# Privacy

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

[PRIVACY.md](../PRIVACY.md) owns the public commitment and support policy.
The [app manifest](../KitchenMemory/Resources/PrivacyInfo.xcprivacy) declares
no tracking or collected data. Its required-reason API is `UserDefaults`
(`CA92.1`) for app-owned preferences and recoverable local state.

## Data boundaries

- [Personal iCloud](personal-icloud-synchronization.md) owns private transport,
  preference scope and the owner lock. [Records maintenance](records-maintenance.md)
  describes retention after deletion.
- [Import and discovery](web-import.md#shortcuts-and-spotlight) covers authenticated
  Shortcuts results and the private Spotlight index. [Web retrieval](web-import.md#security-and-privacy)
  limits requests, redirects and retained source material.
- [Drafts](recipe-draft-history.md), [UndoKit history](undokit-integration.md),
  [staged photos](cooking-session-photos.md#pending-photos) and [timers](cooking-session-timers.md)
  remain local. [Recipe images](recipe-media.md) and accepted Session attachments
  use separate private payloads.

## Diagnostic boundary

Operational diagnostics are the one category the project may have a legitimate
reason to collect in the future. There is no diagnostic collection service in
the application today. Before adding one, the implementation and release
review must:

- identify the specific failure that cannot be diagnosed adequately on-device;
- minimize the data and retention period rather than adopting a provider's
  broad defaults;
- exclude recipe content, preserved source evidence, source URLs, Kitchen and
  recipe identifiers, iCloud account information, and unnecessary device or
  person identifiers;
- prevent diagnostic data from being used for advertising, profiling, or
  product-engagement analytics;
- make any person-facing choice and recovery behavior honest; and
- update the privacy manifest, App Store privacy disclosure, and this document
  before the collecting build is distributed.

Debug logs intended to remain on the person's device follow the same content
rules. A convenient log statement is not sufficient reason to expose kitchen
data or account details.

Follow the [support rules](../PRIVACY.md#debugging-and-support) for private
artifacts. Derive synthetic regressions and delete private material when
diagnosis ends.

## Release review

Every release candidate audits app and bundled dependency API use against the
privacy manifest. Adding a telemetry, crash-reporting, advertising, attribution,
or other data-transmitting dependency is a privacy change even when it arrives
as a transitive package. A manifest copied from an earlier release is not
evidence that the current binary has the same behavior.

The [dependency inventory](../DEPENDENCIES.md#03-source-review) records the
reviewed manifests, including Defaults and UndoKit. Recheck the actual signed
product and its embedded resources before distribution.
