# Kitchen Memory software inventory

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

This inventory covers KitchenKit, third-party source packages and executable build tools
resolved by the committed Xcode workspace, plus pinned GitHub Actions. The machine-readable source of truth
is [`SBOM.spdx.json`](SBOM.spdx.json); `Package.resolved` remains the resolver's
pin record for SwiftPM dependencies. Xcode selects KitchenKit by exact Git
revision. CI checks the project requirement, resolved revision, source checkout,
SPDX entry, and the package’s own dependency pins against the workspace.
The application version must also match the inventory. Git revisions use
[SPDX Git object identifiers](https://spdx.github.io/spdx-spec/v2.3.1/external-repository-identifiers/#f42-gitoid).
Only the downloadable SwiftLint archive has a package checksum.

Kitchen Memory does not download executable code or optional modules at runtime.
Apple operating-system frameworks are supplied by the supported platform and
SDK rather than vendored into the application, so they are outside this source
package inventory.

## Runtime components

| Component | Version | License | Purpose |
| --- | --- | --- | --- |
| [KitchenKit](https://github.com/ctwelve/KitchenKit) | [9f08ade](https://github.com/ctwelve/KitchenKit/commit/9f08ade51000e7896a71b086317d69f9f05dff6c) | MIT | Shared Recipe, planning and cooking rules, model and repository adapters |
| [UndoKit](https://github.com/Folio-Suite/UndoKit) | 1.1.0 | MIT | Device-local [Undo and Redo](docs/undokit-integration.md) for Recipes, organization, planning and cooking |
| [Defaults](https://github.com/sindresorhus/Defaults) | 9.0.9 | MIT | Typed application preferences, observation and scoped iCloud key-value sync |
| [swift-collections](https://github.com/apple/swift-collections) | 1.7.0 | Apache-2.0 WITH Swift-exception | `DequeModule` for the ordered Cooking Session outbox, stack-safe causal-graph worklists, and Logic dependency discovery; `OrderedCollections` for first-seen identity coalescing; `HeapModule` for ready organization receipts |
| [swift-algorithms](https://github.com/apple/swift-algorithms) | 1.2.1 | Apache-2.0 WITH Swift-exception | `Algorithms` coalesces duplicate immutable Recipe rows, preserves first-seen uniqueness, selects bounded maintenance pages, and stops import yield discovery at the first valid value |
| [swift-numerics](https://github.com/apple/swift-numerics) | 1.1.1 | Apache-2.0 WITH Swift-exception | `RealModule` transitive source dependency of Algorithms |

Only the `Defaults` library product from that package is linked. `DefaultsMacros` is deliberately
not linked: preferences remain behind Kitchen Memory's testable storage
interfaces, with native Observation forwarding for organization preferences.

Defaults synchronizes the sample onboarding answer and Safari import
destination when [personal preference sync](docs/personal-icloud-synchronization.md#runtime-configuration)
is enabled. Kitchen Memory resets both on account change. Keep value-bearing
`Defaults.iCloud` debug logging disabled.

Organization visibility and scoped disclosure preferences reuse Defaults with
explicit local-only keys. Defaults' KVO keys cannot contain dots, so binding a
scope copies existing dotted-key values to supported keys only when the new
value is absent. Owner/store scope is UTF-8 hex encoded in expansion keys;
Kitchen identity remains part of the key. Boolean and Folder string-array
representations are unchanged. This is a local preference-key adoption, not a
Core Data/CloudKit schema migration. Pending organization commands retain their
separate existing JSON storage and recovery behavior.

`KitchenMemory` and `KitchenKit` link and import the `Collections` umbrella
product. The app uses its deque for the in-memory Cooking Session command outbox
while preserving arrays at the presentation-store codec boundary. KitchenKit
uses deques for causal-graph worklists and dependency traversal, ordered sets for
first-seen identity coalescing, and a heap for causally ready organization
receipts. KitchenKit also links `Algorithms` for immutable-row coalescing, stable
uniqueness, bounded minimum selection for maintenance pages, and first-valid
import yield selection.

The umbrella brings BitCollections, DequeModule, HashTreeCollections, HeapModule,
OrderedCollections, and _RopeModule into the build graph, with implementation
modules including InternalCollectionsUtilities and SpanPreview. This is a
source-import convenience; the SBOM inventories the swift-collections package
regardless of which products are selected. Dead-code stripping remains enabled,
but build-graph membership does not establish which code survives in a shipping
binary. KitchenKit is a dynamic Swift package product. The app links it
directly, as do hosted tests. The app embeds one copy and the resource bundles.
The package owns Algorithms, Collections and UndoKit. App code uses Collections
and UndoKit directly and declares both. The unhosted package tests additionally
use Algorithms and UndoKit. Defaults remains an app dependency.

SwiftPM supplies the transitive Numerics C module map for package clients, the
app and both archive layouts. No Xcode header search path overrides are needed.
Probes invoking `swiftc` outside SwiftPM pass the resolved module map explicitly.
When Xcode extracts a shared Collections framework, the standalone signed tools
embed that generated product alongside KitchenKit and UndoKit.

Binary distributions must reproduce the Apache 2.0 license, the applicable
Swift project copyright attribution, and the Runtime Library Exception alongside
Kitchen Memory's own notices. The reviewed swift-collections 1.7.0,
swift-algorithms 1.2.1, and swift-numerics 1.1.1 tags do not contain a `NOTICE`
file, so they add no upstream `NOTICE` text to reproduce. Before distribution,
the release acknowledgement surface must include the license and exception text
from each resolved source package; the signed-product inspection verifies that
the shipped acknowledgement still matches the resolved graph.

The notice resource [ThirdPartyNotices.txt](KitchenMemory/Resources/ThirdPartyNotices.txt) contains the complete MIT
texts for Kitchen Memory and KitchenKit (identical), Defaults, and UndoKit and the upstream license,
copyright, and Swift Runtime Library Exception texts for Collections,
Algorithms, and Numerics. A hosted test checks the compiled resource against the
reviewed digest. The [0.3 signed-product inspection](https://github.com/ctwelve/KitchenMemory/blob/4a930de84c1180ad2736598c89dec38f200af2c7/docs/release-dependencies-0.3.md)
records actual linkage, privacy manifests, and packaged notices; passing source
checks alone does not prove those files were packaged.

### UndoKit integration

KitchenKit and the app both require `1.1.0..<1.2.0`. The package, both
examples and the app lockfiles select 1.1.0. Review patch updates together so
the standalone tests exercise the same revision as the app. Moving to 1.2
requires changing both requirements.

KitchenKit, the app and hosted tests link the same dynamic source-package
product. The app embeds and signs it beside KitchenKit. Verify one UndoKit
framework and the compiled History model and privacy manifest in
`UndoKit_UndoKitPersistence.bundle` in the signed product.
[Production history and the Testing-only harness](docs/undokit-integration.md)
share that supply route. An XCFramework substitution would require separate
resource, signing and toolchain checks.

## Build and resolution components

| Component | Version | License | Purpose |
| --- | --- | --- | --- |
| [SwiftLintPlugins](https://github.com/SimplyDanny/SwiftLintPlugins) | 0.65.1 | MIT | Direct SwiftPM build-tool plugin used by Xcode targets |
| [SwiftLintBinary](https://github.com/realm/SwiftLint) | 0.65.1 | MIT | Executable artifact selected by SwiftLintPlugins; SHA-256 pinned in the SBOM |
| [swift-syntax](https://github.com/swiftlang/swift-syntax) | 604.0.0 | Apache-2.0 WITH Swift-exception | Resolved for Defaults' optional macro targets. Kitchen Memory does not link `DefaultsMacros`. |

The CI tooling is also pinned and inventoried: [actions/checkout 7.0.1](https://github.com/actions/checkout/releases/tag/v7.0.1)
and [actions/upload-artifact 7.0.1](https://github.com/actions/upload-artifact/releases/tag/v7.0.1),
both MIT. Their bundled JavaScript dependency graphs are not individually
enumerated in this source inventory. Checkout retains disabled credential
persistence; we do not enable its unsafe fork-checkout override. The existing
workflow triggers and artifact names/retention remain unchanged. These actions
require a Node 24-capable Actions runner (2.327.1 or later); GitHub-hosted runners
supply it. Their remote execution still requires a subsequent CI run.

Xcode Cloud bypasses interactive package-plugin fingerprint approval because it
cannot answer that prompt. That exception is bounded by exact revisions in
`Package.resolved`, the SwiftLint artifact checksum, this inventory, and review
of every dependency update.

## 0.3 source review

The working application is **0.3.18** with source build number **1**.
[Release engineering](docs/release-engineering.md) distinguishes source,
submission and publication. The December 12 review checked the resolved sources,
Actions revisions, SwiftLint archive digest and distributed notices.

| Component | Reviewed capability and disposition |
| --- | --- |
| [Defaults 9.0.9](https://github.com/sindresorhus/Defaults/releases/tag/9.0.9) | Swift 6.2, iOS 14/macOS 11 minimum. MIT. Its library uses person-directed iCloud key-value transport and declares no collected data; UserDefaults reason C56D.1 remains in its privacy manifest. Optional macro targets resolve SwiftSyntax but are not linked. |
| [Collections 1.7.0](https://github.com/apple/swift-collections/releases/tag/1.7.0) | selected manifest uses Swift 6.2. Apache 2.0 with Swift exception; no package dependency, plugin, executable/binary target, privacy manifest, or runtime network operation in the selected library products. |
| [Algorithms 1.2.1](https://github.com/apple/swift-algorithms/releases/tag/1.2.1) | Swift 5.7. Same Swift-project license; Numerics is its only package dependency. No plugin, executable/binary target, privacy manifest, or runtime network operation. |
| [Numerics 1.1.1](https://github.com/apple/swift-numerics/releases/tag/1.1.1) | Swift 5.9. Same Swift-project license; no further package dependency or executable/plugin/binary target. Its C shim remains a build input; no direct application import or new runtime transport. |
| [SwiftSyntax 604.0.0](https://github.com/swiftlang/swift-syntax/releases/tag/604.0.0) | Swift 5.9 manifest, matching the installed Swift 6.4 generation. Apache 2.0 with the Swift exception. No root package dependency, plugin, binary target, or privacy manifest. 604.0.0 is stable and within Defaults’ declared dependency range. |
| [UndoKit 1.1.0](https://github.com/Folio-Suite/UndoKit/releases/tag/1.1.0) | Swift tools 6.0, macOS 14/iOS 17 minimums, dynamic library product and separate ScaleProbe executable target. MIT. No external package dependencies, plugins or binary targets. UndoKitPersistence owns the versioned model and unchanged privacy manifest. It declares no tracking or collected data and lists File Timestamp reasons C617.1/3B52.1 and Disk Space reason E174.1. |
| [SwiftLintPlugins 0.65.1](https://github.com/SimplyDanny/SwiftLintPlugins/releases/tag/0.65.1) / [SwiftLint binary](https://github.com/realm/SwiftLint/releases/tag/0.65.1) | MIT, Swift tools 5.9/macOS 12 plugin minimum. Build and command plugins wrap the checksum-pinned executable; command-plugin write permission applies to explicit fixes. No product runtime linkage or new permissions. |

The selected revisions and SwiftLint binary checksum are recorded in the SBOM.

## Update procedure

For every dependency change:

1. review the upstream source, changelog, license, privacy manifest, products,
   transitive graph, and executable artifacts;
2. confirm that the dependency's terms permit its intended distribution with
   the MIT-licensed application, preserve every required notice, and remain
   compatible with Kitchen Memory's no-collection privacy stance;
3. update `Package.resolved`, `SBOM.spdx.json`, and this human explanation in the
   same change;
4. run `ruby Tools/Tests/check_software_inventory_test.rb` and
   `ruby Tools/check-software-inventory.rb`; and
5. inspect the final signed application for bundled privacy manifests and
   unexpected frameworks before release.

The inventory describes reviewed source inputs; it is not a vulnerability scan
or a claim that an upstream component has no defects. It exists so later
security review has exact names, versions, revisions, licenses, roles, and
relationships to examine.
