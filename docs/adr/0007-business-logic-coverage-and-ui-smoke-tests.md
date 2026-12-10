# ADR 0007: Prioritize complete business-logic coverage and constrain UI automation

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

## Status

Accepted.

Amended by [ADR 0012](0012-consolidate-business-code-in-kitchenkit.md) and
[ADR 0013](0013-unified-native-multiplatform-app-target.md): the
coverage-versus-UI investment policy remains, but `KitchenKitTests` is now one
unhosted target and `KitchenMemoryTests` is one multiplatform hosted target.
Originally, each shared scheme built only its primary product and referenced one checked-in
test plan; the plan is the sole owner of test-target membership.
`KitchenMemory.xctestplan` ran hosted tests plus the shared top-level UI target on
both native destinations, while `KitchenKit.xctestplan` runs the unhosted
framework suite. Both originally used `Testing` as the default Test configuration. Names
below record historical topology where applicable, not the live project contract.

Amended on 2026-12-09 for feature development. GitHub and the default local
application plan run hosted tests with the shared UI target disabled. The
Cloud release plan continues to run UI smoke tests on both platforms.

Amended on 2026-10-21 for [saved-Recipe undo #237](https://github.com/ctwelve/KitchenMemory/issues/237):
the unhosted KitchenKit Test action uses `Debug`, with the test plan's package
resource path pointing to its built products. UndoKit's generated resource
accessor supports that override only in a Debug package build; the custom
`Testing` configuration builds the package without it. This keeps real durable
history tests unhosted and preserves the exact business-logic coverage gate.
Application tests retain `Testing`. See the
[test matrix](../continuous-integration.md#scheme-plan-and-destination-contract) for the
current harness contract.

Amended on 2026-09-02 to clarify that the current UI target proves only
accessible top-level structure and navigation. It does not repeat feature
behavior or claim comprehensive assistive-technology validation.

Amended on 2026-09-22 with maintainer agreement: the sidebar's hidden,
temporarily revealed, and pinned modes are core primary-navigation accessibility
states. Bounded native checks of destination reachability and accessibility-tree
availability across those modes are within the shell suite's scope.

Amended on 2026-10-19 for authorized [UndoKit qualification #236](https://github.com/ctwelve/KitchenMemory/issues/236):
the UI runner may terminate and relaunch a disposable native host to prove a
process-lifecycle contract that a hosted test cannot establish within its own
process. This narrowly scoped exception uses synthetic stores and stable
diagnostic identifiers; it does not expand ordinary feature-workflow automation.

Amended by [ADR 0019](0019-stage-accessibility-acceptance-at-beta.md): Issue 132
has settled the staged alpha/beta accessibility policy. Its former future-decision
references below are historical; the current protocol is in
[accessibility engineering](../accessibility-engineering.md). Comprehensive
validation follows a comprehensive UI design pass and gates beta, while bounded
alpha checks and known core-path barriers remain release obligations.

## Context

Kitchen Memory's domain rules, product operations, import behavior, and
persistence contracts are durable product investments. The current shared
SwiftUI interface is deliberately replaceable scaffolding. Its modal editing
flows, detailed layout, visible copy, and accessibility hierarchy are expected
to change as the Mac and mobile experiences mature.

Broad UI automation has imposed a disproportionate maintenance cost on this
provisional interface. Interaction-heavy scripts mostly prove that XCUITest can
tap and scroll through the current SwiftUI layout. They duplicate behavior that
is proved more deterministically below the view layer and do not establish that
a screen reader receives a coherent interface. Stable automation identifiers
make elements findable; they are not accessibility evidence by themselves.

## Decision

Target complete automated coverage of executable business logic, including its
meaningful branches, boundary cases, failure behavior, and preservation rules.
Keep that logic outside views so the domain, Logic, import, and persistence
suites can exercise it deterministically without launching the application UI.

Use UI automation only to establish that the durable application shell exposes
meaningfully named top-level accessibility elements and that its principal
destinations are reachable:

- the recipe library and its recipe links;
- Sessions, Deleted Items, and Recovery;
- Settings; and
- the startup-failure recovery action.

Navigation activation is permitted only as the minimum action needed to reveal
and inspect a top-level destination. This includes hiding, temporarily revealing,
and pinning the sidebar, then checking that named destinations are exposed or
removed as appropriate. Pointer exit and native leading-edge navigation, including
the right edge in RTL layouts, may be exercised to establish that accessibility
contract. These checks do not assert incidental tree shape or establish VoiceOver
usability. Outside this bounded primary-navigation scope, do not use UI automation to re-prove
feature workflows, state transitions, framework-standard button behavior,
provisional editor layout, scrolling, disclosure state, exact visible strings,
or incidental accessibility-tree shape. Do not locate controls by coordinates.
A feature whose behavior can be verified below the view layer must be tested
there.

For the process-lifecycle qualification exception above, the runner may seed one
synthetic action, terminate the app, relaunch with the same isolated fixture
identity, and inspect minimal diagnostic state and Undo/Redo availability.
The diagnostic value is test evidence, not a shipping-copy assertion. Lower-level
tests still own domain behavior, failure semantics, native text priority and
window isolation. The harness is compiled only under `TESTING`, cannot select a
production store, and does not establish human accessibility acceptance.

The current suite checks only a narrow semantic floor: required landmarks and
actions exist in the accessibility hierarchy, have meaningful names, are
enabled where appropriate, and reveal the expected destination structure. It
does not prove focus order, grouping quality, spoken phrasing, gesture behavior,
Dynamic Type, Switch Control, keyboard completeness, or VoiceOver usability.
[Issue 132](https://github.com/ctwelve/KitchenMemory/issues/132) holds the future
work to define a layered accessibility-first testing strategy before broader UI
automation returns.

Keep the multiplatform `KitchenMemoryTests` target and the `Testing`
configuration non-UI. `KitchenMemory.xctestplan` contains that hosted target and
the bounded `KitchenMemoryUITests` smoke target; the same saved plan is an
application correctness gate on iOS Simulator and native macOS. Both use the
least-privilege disposable `Testing` host by default. The actual `Production`
application must not contain the disposable UI-test storage switch.

`KitchenKitTests` is one standalone, unhosted XCTest target. The `KitchenKit`
scheme and `KitchenKit.xctestplan` run it once on the canonical macOS
destination and generate the exact line-coverage artifact. Shared property-test
support is compiled directly into that target rather than becoming another
production module. Both application destinations remain required because
native composition, resources, build settings, and runtime behavior can fail
independently of the shared source metric.

Continue to use native controls, semantic structure, and sensible accessibility
names during prototyping. Human VoiceOver, keyboard, and platform accessibility
inspection remain necessary evidence at acceptance gates. Defer exhaustive
automated audits, screenshots, exact-focus scripts, and interaction-specific UI
coverage until the relevant interface is stable enough to represent a shipping
contract and Issue 132 defines the appropriate test layers.

Coverage percentage is evidence, not a substitute for test quality. Generated
code, declarations without executable behavior, and unreachable defensive paths
must not motivate artificial tests. Any exclusion from the business-logic
coverage target should be narrow and documented.

The direct Apple-runtime bridges in `PersonalCloudStatusMonitor.swift` and
`CloudKitKitchenOwnerIDResolver.swift` are such exclusions. They perform real
`CKContainer` account queries, and the status monitor receives a Core Data
CloudKit event object that Apple does not expose a public initializer for. The
deterministic status reducer is isolated in `PersonalCloudStatus.swift`, and the
owner resolver's opaque container-scoped mapping is isolated from its account
query; both remain subject to focused deterministic tests. Adapter tests still
exercise notification delivery, concurrency hops, and stale-result rejection.

## Consequences

- Business-rule changes are incomplete until their success, failure, boundary,
  and preservation behavior is covered below the UI.
- UI tests remain fast and few, use identifiers only to locate semantic
  elements, and assert accessible names rather than treating identifiers as
  accessibility proof.
- Hosted correctness tests may execute in parallel, while the UI target
  remains serial so every flow owns one deterministic application lifecycle.
- The standalone core lane supplies the canonical exact framework coverage
  artifact; both destination-level application-test runs remain correctness gates.
- Provisional UI can be redesigned without repairing tests that encode obsolete
  presentation choices.
- Accessibility remains a product requirement. The small automated shell suite,
  human assistive-technology acceptance, and future accessibility-first test
  strategy make distinct, explicitly bounded claims.
- Internationalization work can establish String Catalogs and localized
  behavior before tests treat user-facing copy as a stable contract.
- ADR 0005 still governs test frameworks and code comprehension; this decision
  narrows where each kind of test should be invested.
- [ADR 0013](0013-unified-native-multiplatform-app-target.md) defines the native
  multiplatform app target and shared application plan without changing this
  division between durable logic coverage and application-shell smoke coverage.
