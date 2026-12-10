# Privacy

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

- Status: Accepted direction
- Date: 2026-08-23

Kitchen Memory is not interested in learning about the person using it. Recipe
content exists to serve that person's kitchen, not to produce analytics,
advertising profiles, engagement measurements, or saleable data.

The shipped privacy manifest must describe the code in the current release. The
application declares no tracking and no collected data. Its only declared
required-reason API is `UserDefaults`, used for the sample-recipe onboarding
answer, the device-local iCloud synchronization choice, local organization/display
preferences, and recoverable Cooking Session presentation state. The latter
includes the current Session, ordered pending commands, Session Entry Drafts,
local visits, and reading preferences. These presentation values remain on the
device; accepted cooking evidence has its separate persistence and synchronization
contract. The onboarding answer and the explicitly selected Safari import
Folder destination use private iCloud key-value storage when personal preference
synchronization is enabled. The synchronization choice and other local
presentation preferences must not travel through that preference transport.
Private iCloud
synchronization is a person-directed product function, not telemetry, and must
never be repurposed as an analytics channel.

UndoKit 0.2.2 supplies the device-local ordered history used by ordinary Recipe,
organization, Plan and Session actions. Production histories are scoped to the
Kitchen Owner, store, Kitchen and logical window; they never synchronize through
CloudKit or preferences. Draft and history media retention preserve only the
bytes needed for supported recovery and reversal. Reset and explicit scene
retirement follow the [history ownership contract](undokit-integration.md).
Testing-only qualification uses synthetic values and disposable local stores.
The reviewed package privacy manifest declares no tracking or collected data and
required-reason use of file timestamps (C617.1, 3B52.1) and disk space (E174.1).
Source inspection does not establish distribution packaging; release review must
inspect the actual signed product and its privacy manifests.

Cooking Session Delete is reversible. The app retains the Session's
authoritative evidence, deletion markers, and later Restore evidence in the
person's local store and, when private iCloud synchronization is enabled, their
private iCloud database. That retention is necessary to prevent a disconnected
device from silently resurrecting deleted work and to keep Recovery honest.
Session evidence has no automatic expiry, pruning, or Empty Deleted Items
action. Recipe payload and organization maintenance follow their separate
[retention contracts](records-maintenance.md).
The feature adds no analytics, telemetry, diagnostic upload, or third-party
data recipient and does not change the no-collected-data privacy declaration.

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

When a person deliberately supplies a private artifact for support, the project
may inspect only what is necessary to answer that report. Any private data
exposed during debugging is temporary: delete it when the immediate diagnostic
need ends, and do not retain it as a fixture, regression corpus, issue
attachment, or institutional memory. Derive the smallest non-private regression
case that still proves the defect.

Private debugging material must never appear in a public issue, commit, pull
request, documentation page, presentation, model-training corpus, or other
public context. This includes recipe JSON, preserved source evidence, family
recipes, photographs, account details, identifiers, and logs that contain any
of them. Explaining a defect never requires publishing Aunt Matilda's secret
artichoke dip recipe.

## Release review

Every release candidate audits app and bundled dependency API use against the
privacy manifest. Adding a telemetry, crash-reporting, advertising, attribution,
or other data-transmitting dependency is a privacy change even when it arrives
as a transitive package. A manifest copied from an earlier release is not
evidence that the current binary has the same behavior.

Swift Collections, Swift Algorithms, and the transitive Swift Numerics package
contain no privacy manifest, tracking, data collection, networking, plugins,
executables, or binary artifacts at the reviewed revisions. They perform
in-process collection and sequence operations only. Their absence from the
application privacy manifest is deliberate, but the signed product must still
be inspected for every embedded framework and privacy manifest before release.
