# Timer source module and private framework trial

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

2026-12-10 · [#336](https://github.com/ctwelve/KitchenMemory/issues/336)

Keep the timer source module in KitchenMemory and defer a shipping KMTimers
target. An independent client exercised the framework successfully. The same
client built and ran with the app's timer sources, and the framework removed no
system dependency from the two products taken together. KitchenMemory is the
only production consumer. Revisit the decision if another consumer needs the
timer collection, a dependency can be removed, or application build measurements
show a worthwhile target split.
[ADR 0012](../adr/0012-consolidate-business-code-in-kitchenkit.md),
[ADR 0023](../adr/0023-interface-first-source-organization.md)

## Responsibilities and dependencies

| Responsibility | Retained source module | Private framework trial |
| --- | --- | --- |
| Countdown transitions, file acceptance, and alert reconciliation | The observable collection and JSON file adapter live under the app's Modules/CookingTimers. The collection takes clock, storage, and alert adapters. | The same implementation compiles with Foundation and Observation. A client supplies a file URL, clock, and alert adapter. The framework chooses which requests are due and when they may change. |
| Storage details | The app's test seam accepts an internal storage adapter. The file store owns validation, JSON encoding, atomic writes, and the backup exclusion. | The storage protocol, file store, and stored timer state stay internal. The package-level client can read timer status and supply a file URL, which couples it to file-backed construction. The trial retains the timer value's Codable conformance. |
| App integration | The app chooses the owner, durable store, and Kitchen scope. One prepared collection serves its library windows. The app installs the notification delegate, supplies localized notification content, handles scene activation, presents elapsed timers, and accepts local Finish choices. | The app would keep those responsibilities and depend on the timer module through the alert and collection contracts. No import of KitchenMemory, KitchenKit, UndoKit, SwiftUI, or UserNotifications is required by the framework. |
| Resources | The app owns localized timer copy and the generated localization symbols. Timer JSON is runtime data in scoped Application Support. | The trial has no bundled resources. Localization and bundle lookup stay in the app. A shipping target would need its own resource ownership and lookup policy if it later acquired resources. |

[Timer contracts](../../KitchenMemory/Interface/CookingTimers/CookingTimerDependencies.swift),
[countdown and reconciliation](../../KitchenMemory/Modules/CookingTimers/CookingTimers.swift),
[file acceptance](../../KitchenMemory/Modules/CookingTimers/CookingTimerFileStore.swift),
[scoping](../../KitchenMemory/Modules/Composition/LocalCookingWorkScope.swift),
[native notifications](../../KitchenMemory/Modules/CookingSession/CookingTimerNotifications.swift),
[scene presentation](../../KitchenMemory/Modules/CookingSession/CookingTimerViews.swift),
[Finish choice](../../KitchenMemory/Modules/CookingSession/CookingTimerFinishChoice.swift)

## Isolated trial

Both builds used Swift 6 language mode, MainActor default isolation, and the
27.2 SDKs from Xcode 27.2 (27B52) on arm64. A disposable command-line client
used the same injected clock, temporary JSON file, and alert probe in both
builds.

- For the source module, compile the two implementation files, the dependency
  declarations, and the client in one invocation.
- For KMTimers, copy those three timer source files. Expose the collection,
  timer status and metadata, and alert adapter to the app with Swift package
  access. Add a file-URL convenience initializer over the internal file
  adapter. Use the same Swift package name for the two compiler invocations.
  Emit a Swift module and dynamic library into KMTimers.framework with install
  name @rpath/KMTimers.framework/KMTimers. Compile the client separately with
  import KMTimers, link via the framework search path, and use the executable
  directory as the run path.
- Compile and run on macOS. Repeat the compile and link for
  arm64-apple-ios27.0-simulator. Inspect both client binaries and the timer
  library with otool, vtool, and codesign. Negative typechecks from the
  importing client failed on the internal storage protocol, concrete file store,
  and stored state as intended.

Both Mac runs passed the same behavior checks. A denied alert left a running
timer available. A scheduling error left the accepted file intact and a later
refresh retried it. A blocked file write left the countdown and its request
intact. At the successful retry, a second collection opened from the alert
removal callback already saw the paused timer. Reopening preserved the pause,
resume used the remaining interval, and restart restored the original duration.
An expired timer reopened as elapsed and yielded no desired request. An
unreadable file rejected ordinary changes, preserved its bytes, and skipped
alert reconciliation. The simulator binaries linked and had iOS Simulator
platform load commands. The command-line trial ran on Mac.

| Observation | Source module | Private framework |
| --- | ---: | ---: |
| Compiler invocations for fresh outputs | 1 | 2 |
| Mac build wall time, three alternating samples with a warmed SDK cache | 1.44, 1.83, 1.51 s | 1.26, 1.34, 1.46 s |
| Bytes in the unstripped Mac client and any private framework binary | 301,640 | 134,488 + 258,872 |
| Extra dynamic load product | 0 | 1 |

The timing covers just the little client and timer files. It gives no basis for
a claim about full or incremental KitchenMemory build time. The byte counts
exclude Swift module metadata, packaging, and App Store processing. Framework
linkage moved the Swift Observation load from the client to the private library.
The timer framework used the same system libraries that the source build used.
The Mach-O framework binary carried an ad hoc signature. An embedded,
team-signed iOS app or macOS archive was outside this trial.

## Integration and evidence

The app source choice adds no build target or embedding step. The existing test
plan can exercise the alert, clock, and storage seams through the hosted app
tests. A shipping framework could also have an unhosted target for its pure
timer tests. The app would still need hosted tests for live scope, windows,
local Finish and reset. A shipping framework would require an Xcode target and
dependency, signing and embedding on both platforms, and the Interface, Modules,
Resources, and DocC layout. It would also require project and documentation
checks, test plan and coverage accounting, and validation of the signed
application products. The existing project links and embeds KitchenKit with
CodeSignOnCopy and supplies the relevant example.
[Xcode project](../../KitchenMemory.xcodeproj/project.pbxproj),
[project check](../../Tools/check-project-structure.rb),
[Xcode testing](../agents/xcode.md)

The hosted coverage uses real local files for owner, store, and Kitchen
isolation across reopen and clear. A native host test checks that two windows
using the same prepared Kitchen share live timer changes, and windows with distinct
scoped files cannot see that timer. Finish tests exercise
both explicit choices against Session authority. Paused, elapsed and unrelated
timers survive cancellation, and navigation and remote Finish leave the timers
alone. Reset coverage verifies failed timer cleanup blocks the shared Kitchen
reset and that retry completes it. The existing device walkthrough still owns
native notification delivery and presentation qualification.
[Scope tests](../../KitchenMemoryTests/Composition/LocalCookingWorkScopeTests.swift),
[window tests](../../KitchenMemoryTests/Composition/CookingReaderEnvironmentTests.swift),
[timer tests](../../KitchenMemoryTests/Features/CookingSession/CookingTimersTests.swift),
[reset tests](../../KitchenMemoryTests/Composition/LocalCookingResetTests.swift),
[device-local timer contract](../cooking-session-timers.md)
