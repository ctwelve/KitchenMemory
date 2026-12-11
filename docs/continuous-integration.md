# Continuous integration

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

GitHub Actions validates development changes. Xcode Cloud handles deliberate
release candidates and beta testing. [ADR 0021](adr/0021-adopt-platform-27-during-alpha.md)
sets the Xcode 27 and macOS/iOS 27 baseline.

## Scheme, plan, and destination contract

| Scheme and plan | Scheme build product | Plan test targets | Native destination |
| --- | --- | --- | --- |
| `KitchenKitCoverage` with `KitchenKit.xctestplan` | `KitchenKit` | `KitchenKitTests` | native macOS for canonical coverage, both platforms for optimized Cloud tests |
| `KitchenMemory Release` with `KitchenMemoryCloud.xctestplan` | `KitchenMemory` | `KitchenMemoryTests`, `KitchenMemoryUITests` | Cloud iOS or native macOS, `ProductionTesting` |
| `KitchenMemory` with `KitchenMemory.xctestplan` | `KitchenMemory` | `KitchenMemoryTests`, `KitchenMemoryUITests` (disabled) | iOS device, Simulator, or native macOS |

Each shared scheme has one top-level product buildable; Xcode adds dependencies
through ordinary resolution. Its selected plan is the sole owner of test-target
membership: `KitchenKit.xctestplan` contains the unhosted framework target,
the default local and GitHub plan runs hosted tests, and the
Cloud release plan includes hosted and serial UI tests. Development
application tests use `Testing`; the standalone `KitchenKitCoverage` Test action uses
`Debug`. `KitchenMemory Release` uses `ProductionTesting` for Test
and `Production` for Archive. This explicit release scheme preserves ordinary
local test settings while exercising optimized code in Cloud.

`KitchenMemoryTests` and the app link the same dynamic KitchenKit product.
The app embeds and signs that product. Hosted tests use its public API.
The unhosted package suite also exercises internal implementation. Xcode
builds package dependencies without test access in `ProductionTesting`.
For each Cloud test platform, `ci_post_clone.sh` runs the complete unhosted
suite first with the KitchenKitCoverage scheme, `ProductionTesting` and an
explicit `ENABLE_TESTABILITY=YES` override. The override and temporary build
products belong only to that invocation. Both native Mac and iOS Simulator
are required. [The runner](../Tools/run-optimized-package-tests.sh) builds
for testing, stages compiled resource bundles with the unsigned test frameworks
and runs the tests without rebuilding. SwiftPM’s optimized resource accessor
ignores the Debug bundle-path override. A failure stops the workflow before
the hosted and UI suites.
Archive actions use their own unmodified Production settings.

### Private KitchenKit access

Xcode resolves the remote package for normal app builds. The app project
owns only the development and Cloud plans. The unhosted plan and scheme
live together in [Tools/PackageTests](../Tools/PackageTests). Its coverage
workspace opens the locked package as the root so Xcode can discover its tests.

For source checks, `ruby Tools/check-repository.rb` resolves the app’s committed
`Package.resolved` into `.build/SourcePackages` when needed. The package runners
use the same [resolver](../Tools/kitchenkit-package.rb). Run
`ruby Tools/kitchenkit-package.rb --resolve` before opening the standalone
workspace manually. Keep edits in the independent KitchenKit repository.

The [GitHub Actions checkout](../.github/actions/checkout-kitchenkit/action.yml)
reads the exact revision from the app lockfile and uses `KITCHENKIT_DEPLOY_KEY`
only to check out `ctwelve/KitchenKit` there. Both checkouts disable credential
persistence. The Linux contracts verify the checkout on drafts. Native jobs
use system Git to serve that one remote URL from the verified checkout during
the job. The decision and reporting jobs need only the app repository.

To rotate access, add a dedicated read-only SSH deploy key to KitchenKit.
Set its private half as the KitchenMemory Actions repository secret
`KITCHENKIT_DEPLOY_KEY`. Confirm the new key works in Repository contracts,
then remove the previous deploy key. Keep private keys out of files tracked
by Git, job logs and artifacts. Fork pull requests cannot receive the key.

Xcode Cloud uses its own GitHub connection and the project’s HTTPS package URL.
In Xcode’s Report navigator, open Cloud, Control-click KitchenMemory and choose
Manage Repositories. Under Additional, add `https://github.com/ctwelve/KitchenKit.git`.
Grant the existing Xcode Cloud GitHub app access to KitchenKit if prompted.
Check the post-clone log for the pinned checkout before accepting a Cloud build.
See [Apple’s dependency setup](https://developer.apple.com/documentation/xcode/making-dependencies-available-to-xcode-cloud).

### Test runner isolation

Only the disposable `ProductionTesting` app disables hardened runtime, following
[Apple's macOS Cloud test-runner workaround](https://developer.apple.com/xcode-cloud/release-notes/)
(Feedback 11302291). Cloud can re-sign the injected test bundle with a different
team from its host. `Production` archives retain hardened runtime, signing,
and production entitlements; the artifact collector still verifies them.

The hosted `KitchenMemoryTests` and `KitchenMemoryUITests` targets run serially
when enabled. Hosted tests exercise real native windows, first
responders, paste delivery, and undo managers; they are not independent of an
application lifecycle. This also isolates the intermittent iOS native-paste
failure observed under parallel CI execution. Serialization is a controlled
mitigation, not yet proof of that failure's cause. The unhosted `KitchenKitTests`
target remains parallelizable. The UI launch harness terminates a retained macOS
host before applying the disposable UI-testing launch plan. The project-structure
contract enforces parallel framework tests and serial application tests.

The application scheme does not expose Mac Catalyst, Mac Designed for iPhone
or iPad, or visionOS Designed for iPhone or iPad destinations. Compatibility
products require an explicit target and acceptance decision; they are not
incidental CI coverage.

Xcode Cloud workflow metadata lives outside this repository. Inspect live
actions when changing CI; checked-in schemes and plans do not configure those
actions automatically.

## Workflow policy

### Integration and hardening development

`.github/workflows/development.yml` handles PRs against any stack base, merge
queues, main pushes, and manual dispatch. Draft PRs receive fast repository
checks. Review-ready source/base changes require full validation. Native lanes
reuse evidence only for an identical Git tree under the same policy within seven
days, from a successful same-repository Development CI run and its current run
attempt. Missing, expired, incompatible, or unreadable evidence runs the full
suite. Manual dispatch always forces full validation.

`Tools/ci-evidence.rb` records the actual checked-out candidate tree after every
full run. The accepted merge can therefore verify the exact tree without another
native suite. Different merge-queue combinations still require validation.
An edited PR event covers stack retargeting. The required `Development CI` check
keeps the same name for every event. Ready PR description/title edits must reuse
successful evidence for the exact tree or run full validation; a cheap metadata
check cannot authorize merging. Their separate concurrency group prevents them
from cancelling a candidate run. An edit before evidence is available can start
another full run. Draft checks never produce full-validation evidence.

The workflow exposes separate `build`, `core-tests`, `ios-tests`, and `mac-tests`
jobs. Only the two Production builds share a matrix; each matrix entry still has
its own runner and build output. Each application test job builds its own test
products before running them. Job names identify the platform and purpose;
macOS signing is setup within its test job.

The independent lanes are:

- Repository contracts: dependency-free Ruby tooling tests, project structure,
  localization, documentation, software inventory, and release-version checks.
- macOS and iOS `Production` builds, without distribution signing or Archive.
- Optional macOS/iOS Clang analysis through manual dispatch with `analyze: true`;
  use it for relevant C-family/dependency or analysis-setting changes.
- KitchenKit: standalone macOS correctness tests, exact complete line coverage,
  and ordinary-consumer public interface checks.
- iOS application tests: hosted tests on an available iPhone
  simulator at iOS 27.0 or newer.
- Signed macOS application tests: hosted tests with a dedicated development identity.

`Development CI` requires repository checks plus either every native lane's
success or verified reusable full evidence. Only draft PRs use the fast path;
a draft must become review-ready and satisfy validation before merging. A skipped
signing lane, failure, or cancellation cannot pass a full run. Diagnostics and
validation evidence are retained for seven days.

Native jobs use GitHub's `xcode-27` hosted image and explicitly select
`/Applications/Xcode_27.0.app`. The simulator is discovered from the installed
runtimes, not pinned to a device UUID or model name. Package versions come from
`Package.resolved`; each build job checks the reviewed software inventory
before allowing the pinned build-tool plugin to execute.

`Tools/ci.rb` owns the command orchestration, while shared schemes and plans
own configuration and test membership. Local native tests continue to use
[Xcode's Test action](agents/xcode.md). The hosted driver refuses ordinary local
invocation so it cannot silently replace that signing workflow.

Keep feature work in `slice/*`, hardening in `bugs/*`, and release infrastructure
in `release-eng/*`. Focused `codex/*` working branches can feed those lanes.
Stacked PRs receive CI before their base lands. The existing `PR source policy`
check applies when the final integration PR targets `main`.

Local `Develop` builds retain the separate development bundle identifier and
CloudKit container. Testing hosts use disposable state; Production retains the
shipping entitlement set. This migration changes no persisted schema, user
store, release version, or CloudKit service configuration.

### Signing setup

As of 2026-09-24, both secrets are configured in KitchenMemory's `ci-signing`
environment using Folio's dedicated CI development certificate, as authorized
by the maintainer. The identity is shared for now; separate it if project
ownership or organization boundaries later require that separation.

Create the `ci-signing` GitHub environment with `CI_CERTIFICATE_P12_BASE64` and
`CI_CERTIFICATE_PASSWORD`, containing a dedicated Apple Development identity
for the project's team. Do not use a distribution identity. The helper imports
it only into a temporary keychain on a disposable GitHub-hosted runner, restores
the original keychain search list, and removes it even after failure.

Fork pull requests receive neither this identity nor private package access.
Only jobs that need the parent alone can run. A maintainer must review the
change and run it from an in-repository branch to qualify it. No
`pull_request_target` execution is used.

### Branch cleanup

Cleanup follows acceptance and integration; it does not substitute for either.
Confirm that the intended pull request is merged into `main`, its required
pull-request checks passed, and the GitHub `Development CI` push run succeeded for the actual merge commit.
A PR result is not proof of the post-merge result. A deleted remote branch or a
green result from another commit is not proof of the required state.

Inspect local state before switching branches or removing anything:

```sh
git status --short --branch
git worktree list
git branch -vv
gh pr view <number> --json state,baseRefName,headRefName,mergeCommit,url
```

Run the following from the checkout that will keep `main`. If `main` is already
checked out in another worktree, use that checkout. Preserve any uncommitted
work and stop if switching or fast-forwarding fails; do not reset the checkout
to make cleanup succeed.

```sh
git fetch origin --prune
git switch main
git merge --ff-only origin/main
git branch --merged main
```

Pruning removes stale remote-tracking references, not local branches. Verify
that the pull request's merge commit is an ancestor of this updated `main`.
For each explicitly identified completed branch, require that its tip is also
an ancestor of `main` (and appears in `git branch --merged main`). A working
branch merged only into an unaccepted slice is not ready for local cleanup.

For a completed linked worktree, inspect its status, including untracked files,
and confirm its branch or detached HEAD is contained in `main`. Check for
ignored local artifacts that need preserving as well. Remove only that clean,
inactive worktree, from another checkout, before deleting its branch:

```sh
git -C <completed-worktree-path> status --short --untracked-files=all --ignored
git worktree remove <completed-worktree-path>
git branch -d <verified-completed-branch>
```

The paths, branch names, and pull-request number above are placeholders for
the specific work being cleaned up. The merged-branch list is evidence to
inspect, not a bulk deletion list. Leave active, unmerged, unrelated, dirty,
locked, or ambiguous worktrees and branches alone. Never add `--force`, use
`git branch -D`, or use `git reset --hard` or `git clean` to bypass a refusal.
If a squash or rebase means ancestry cannot prove containment, preserve the
branch for explicit reconciliation rather than treating a merged PR as enough.

This lifecycle preserves branch naming, pull-request gates, protected-main
rules, and immutable release tags. It does not authorize deleting release tags
or rewriting historical evidence.

### Main production

The push-to-`main` GitHub run verifies evidence for the actual merged tree. It
runs Production builds and native tests only if reusable evidence is absent.
It does not archive, notarize, upload, or distribute an app.

### Release tags and notarization

[Release engineering](release-engineering.md) owns the version/`RELEASE`/tag
contract, tiered release checks, Archive, signing, notarization, and distribution.
Keep Xcode Cloud's `Tag to release/` workflow and its immutable release evidence.
Xcode Cloud also remains the place for beta-testing workflows; do not infer a
new TestFlight distribution group, audience, or automatic upload from the daily
CI migration.

### Change filters

Daily GitHub checks have no path filter. Release tags accept every file change
because the immutable tag is the deliberate release signal.

### Pull-request gate

Require `PR source policy` and GitHub Actions' `Development CI` on `main`.
The aggregate check has the same name for PR and merge-group runs. Only PRs
into `main` require governed branch names. Stacked PRs to other bases still
receive development checks.

### GitHub enforcement boundary

The live cutover on 2026-09-24 replaced the Cloud PR requirement with
`Development CI`, bound to GitHub Actions (app 15368), alongside `PR source
policy`. Strict mode, required PRs, resolved conversations, administrator
enforcement, and force-push/deletion restrictions remain unchanged.

`Release tag readiness` requires GitHub's `Development CI` (integration 15368),
with no bypass actors. Cloud validation follows the tag and gates collection. The release operator and collector
must verify the successful **push-to-main** run on the exact tagged commit;
a same-named PR check does not establish post-merge acceptance.

The agreed Cloud routing is release-only. The Development Workflow, Merge to
main, and old PR workflows are retired; their history is preserved. The tagged
release workflow has two `KitchenMemory Release` Test actions and two Production
Archive actions, one per platform. Test builds already compile their products;
archives provide the distribution build, so separate Cloud Build actions add no
required evidence. No TestFlight audience is inferred from this configuration.

Release tag readiness requires GitHub's exact-main Development CI result. Cloud
release tests and archives gate collection of the finished artifact, not creation
of the tag that triggers those actions. The collector accepts only a successful
whole Cloud run, including required tests.

Release creation authority and tag immutability remain separate rulesets.
This preserves the immutable tag and owner-only creation policy. Repository
files cannot update Cloud workflows or GitHub protection by themselves.

## Native test boundary

The UI target contains accessible top-level structure and navigation checks,
plus the narrowly scoped disposable process-termination/relaunch qualification
allowed by ADR 0007. The latter uses synthetic diagnostic state to prove a
process boundary that cannot be tested within a hosted test's own process.
It does not expand ordinary feature workflows or standard control activation
coverage. Production builds omit the qualification harness.
Localization of durable copy and formatting proceeds independently, while
comprehensive localized-layout assertions, accessibility audits, focus and
grouping checks, and interaction-specific UI suites are deferred until the
comprehensive UI design pass and per-workflow stabilization required for beta.
The accepted alpha/beta gates and alternate evidence for tooling failures are
defined in ADR 0019. See
[ADR 0007](adr/0007-business-logic-coverage-and-ui-smoke-tests.md) and
[accessibility engineering](accessibility-engineering.md). Localization
ownership and its non-UI testing boundary are described in
[localization architecture](localization-architecture.md).

The `Testing` and `ProductionTesting` configurations deliberately omit the
shipping entitlement files and retain the project-owned sandbox capabilities. Their application-hosted tests do not
carry personal CloudKit or push-notification capabilities. This is least
privilege on iOS and is also required because Xcode Cloud's macOS test runner
cannot launch a host application carrying those restricted entitlements.
Development and production configurations retain the complete entitlement set;
the testing exception does not alter a shipped application.

### Cloud UI testing

Cloud UI testing is enabled in `KitchenMemoryCloud.xctestplan`, including its
serial UI target. During feature development, GitHub and the default local
`KitchenMemory` plan skip UI automation on both platforms. Select the
`KitchenMemoryCloud` plan in Xcode to run UI tests explicitly.
The [0.3.5 validation](https://github.com/ctwelve/KitchenMemory/blob/b36c3f63a2a017a59bad9fc5f0007971008134fb/docs/continuous-integration.md#cloud-ui-testing)
ended the temporary suspension in #155. The original cause remains unknown.

Keep the disabled target reference in the development plan. When routine UI
testing resumes, update the plan and the project-structure policy together.
Historical context: [the activation research](https://github.com/ctwelve/KitchenMemory/blob/ed91dc532235e0bd6c1571853c0ccb78eee62b66/docs/research/macos-cloud-ui-test-activation.md).

Application-hosted XCTest processes also select an in-memory store in those two
testing configurations by detecting Xcode's hosted-test environment. This keeps
the saved application plan disposable without relying on a plan-level launch
argument. UI navigation tests pass their own harness argument and use the same
disposable `Testing` host by default. Ordinary development and production
launches continue to use durable storage; `ProductionTesting` remains available
for an explicitly selected release-optimized smoke run.

UI navigation launches also ignore persisted application-window restoration state.
On macOS, XCUITest can nevertheless relaunch a live `WindowGroup` application
without creating its primary window. The navigation harness detects the missing
expected surface and invokes the public Command-N New Window path before making
assertions. This keeps launches deterministic without depending on localized
menu copy or altering ordinary application behavior.

The localization contract test reads an exact JSON copy of the raw String
Catalog from its test bundle. A declared test-target build phase embeds that
copy while the source checkout is available. This is necessary because Xcode
Cloud may execute `test-without-building` on a different host that receives the
test products but not the original repository path recorded by `#filePath`.

The KitchenKit lane enables code coverage explicitly; the two app-hosted plans
do not. Framework and both native application runs are correctness gates. Evaluate durable
domain, import, persistence, and product-logic sources separately from SwiftUI
views and test bundles; an app-wide percentage is not the business-logic
metric. Use uncovered executable lines to find missing behavior and boundary
tests, not to justify exercising provisional views through UI automation.

### KitchenKit coverage gate

Generate a fresh coverage bundle from the complete standalone KitchenKit suite
and apply the gate in the same run:

```sh
Tools/run-core-framework-coverage.sh
```

The runner creates a unique evidence directory under `/private/tmp`, prints its
location, runs the shared `KitchenKitCoverage` scheme and its explicit plan with
explicit code coverage in `Debug`, and invokes the checker only after Xcode succeeds. This
macOS result is the canonical exact line-coverage artifact for KitchenKit. It
does not replace either app correctness lane or the separately selected UI
smoke target. The runner also compiles an ordinary `import KitchenKit` client
against that build with `Tools/check-ingredient-authoring-interface.rb`. Supported
live-draft operations must compile; direct session replacement, ingredient writes,
and retired low-level text/history APIs must fail access checking. This gate uses
neither `@testable` nor access-control overrides.

The standalone plan supplies `PACKAGE_RESOURCE_BUNDLE_PATH=$(BUILT_PRODUCTS_DIR)`
for the KitchenKit and UndoKit Swift package resource accessors. That accessor honors the
override only when the package is compiled with `DEBUG`; Xcode maps the custom
`Testing` configuration to an optimized package build without that condition.
Using `Debug` keeps the framework suite unhosted while locating the package's
compiled model bundle. The ordinary-consumer interface check reads the same
`Debug` products. This harness configuration does not establish optimized
production acceptance; the application and release lanes retain their own
configurations.

To check an existing result bundle directly, pass it to:

```sh
Tools/check-core-framework-coverage.sh /path/to/Tests.xcresult
```

Keep the adjacent clean DerivedData directory with the result bundle. The
checker uses the Xcode compile log to verify each source and its target, then
reads LLVM integer line counts in the linked dynamic product with the matching
profile. Xcode's target summary can omit statically linked package sources.
Every measured line must run, including those in both private targets.
Missing targets, stale inputs or profiles, and changed project or package
membership invalidate the evidence. The core lane also runs the two-process
companion. The macOS build lane opens an exported ZIP and checks its JSON.

The narrow Apple-runtime exceptions are `PersonalCloudStatusMonitor`,
`CloudKitAccountChecker`, and `CloudKitKitchenOwnerIDResolver` under
`KitchenKit/Interface/Persistence/Cloud/`. The account checker was formerly
colocated with the monitor; splitting its file does not change this boundary.
Their deterministic status reducer remains inside the exact gate.
`KitchenKit/Modules/Logic/PrivatePhotoJPEGEncoder.swift` is the narrow ImageIO
encoding exception: allocation and finalization depend on native runtime
resources. Input limits, JPEG validation, pixel preparation and photo recovery
remain inside the exact gate. Missing exception paths fail validation explicitly
so a source move cannot silently change the accounting.

### Deterministic property-test corpora

Property tests load named entropy seeds from
`KitchenKit/Tests/Support/PropertyTestSeeds.json`. Failure messages record
the seed and case number so a generated input can be replayed exactly. The test
harness verifies catalog integrity, proves that changed seeds produce different
raw and derived corpora, and pins a known-answer vector so an accidental generator
rewrite cannot silently change the meaning of an existing seed/case pair.

## Persistence checks

Use disposable in-memory stores for isolated operations and temporary SQLite
stores for durability. Close and reopen before replaying a command. Check
that an exact retry has one effect, changed reuse fails, and failed writes
leave no partial evidence. Exercise local-only history, remote refresh and
owner lockout with injected signals. Record [signed device checks](personal-icloud-synchronization.md#10-validation-boundary)
separately from deterministic delivery tests.

## Repository contracts

`ci_scripts/ci_post_clone.sh` resolves the locked sources, runs the Ruby checker
tests, and validates project structure, localization, software inventory,
release versions and [documentation](documentation-maintenance.md) before building
the package or running build plugins.
Run the same checks locally with `ruby Tools/check-repository.rb`.

The existing project checker owns target, source taxonomy, scheme/plan, resource,
plist, and entitlement invariants. The documentation checker connects navigable
current guidance to those same source inputs; historical records are exempt
from current-topology assertions, not from local-link checks.

## Build settings baseline

All three project targets and all five configurations share a macOS/iOS 27.0 minimum.
This alpha compatibility decision is recorded in [ADR 0021](adr/0021-adopt-platform-27-during-alpha.md).

The project checker rejects lower project defaults or divergent target overrides.
The launch storyboard is refreshed with Xcode 27's Interface Builder upgrader;
its object identifiers and layout remain stable. Resource schema numbers such
as storyboard `3.0` and “Xcode 8 format” are serialization identifiers, not OS
minimums.

Xcode's recommended localizability analysis, dead-code stripping, and String
Catalog symbols remain enabled. No outstanding recommended-setting warning was
shown by Xcode 27 during this audit. Do not copy settings from Folio wholesale:
KitchenMemory's Swift, multiplatform framework build has different
requirements from Folio's Objective-C Suite installation.

KitchenKit is a dynamic package product, embedded and signed in the app's
standard Frameworks directory. All project configurations explicitly set
`MERGED_BINARY_TYPE = none`, and the project checker rejects automatic merging.
The app uses its platform-standard Frameworks runpaths. The former `@loader_path/../ReexportedBinaries` workaround is removed;
it applied to Xcode's automatic-merging development layout.

SwiftPM handles the transitive Numerics module map during normal builds and
archives. Standalone scripts invoking `swiftc` directly locate the resolved
headers and package products explicitly. Only the standalone signed tools
copy the required frameworks and package resource bundles themselves.

`Tools/StartupMeasurements/measure.py` sets `DYLD_FRAMEWORK_PATH` only for its
local measurement subprocess. It is not a shipped app setting or CI environment.
The signed GitHub Mac lane verifies the test host's team signature, Hardened
Runtime, sandbox, and library validation before starting tests.

## Static analysis

The saved application schemes use `Testing` for Analyze. Project build
settings select Xcode's `deep` static-analyzer mode specifically for the Analyze
action, while the invocation selects the desired configuration. The analyzer
does not run during every ordinary build, avoiding a slower duplicate pass
during day-to-day development.

Run the same action locally with:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -skipPackagePluginValidation analyze \
  -project KitchenMemory.xcodeproj \
  -scheme KitchenMemory \
  -configuration Testing \
  -destination 'platform=macOS' \
  -derivedDataPath /private/tmp/KitchenMemoryAnalyze \
  CODE_SIGNING_ALLOWED=NO
```

## SwiftLint

SwiftLint is a pinned Swift package build-tool plugin attached to the native
application and test targets. The independent package has no dependency on
the app's build plugins.

The root `.swiftlint.yml` is the development policy: violations retain their
configured severities instead of being promoted globally. File length warns
above 400 lines and becomes an error above 1,000 lines. The goal remains a
warning-free tree, but an ordinary maintenance warning does not block local,
slice, or bug work. Strict warning promotion may later be attached explicitly
to the `Production` configuration rather than inherited by every build.

The opt-in rules are deliberately limited to product safety and lifecycle
mistakes, collection correctness and avoidable work, SwiftUI accessibility
contracts, and test quality. Formatting preferences that would create broad
mechanical churn are not CI policy.

When adding an opt-in rule:

1. audit it across the application, KitchenKit, the hosted application-test
   target, and the shared UI-test target;
2. confirm that its findings represent defects or an agreed maintenance cost;
3. bring the current tree to zero violations before making it required; and
4. avoid a baseline unless an incremental migration has been explicitly chosen.

Xcode Cloud's noninteractive environment cannot approve package-plugin
fingerprints. The executable `ci_scripts/ci_post_clone.sh` enables Xcode's
package-plugin fingerprint bypass before each action. This is acceptable only
because `Package.resolved` pins the SwiftLint plugin revision; dependency updates
must be reviewed like source changes.

## Maintenance

The retained Cloud workflows use a shared macOS alias. Inspect its live mapping
when preparing a candidate; historical host selections are not proof of the
current environment. Reconsider an oldest-supported compatibility lane before
external beta, alongside the candidate's supported-user matrix.

Treat every environment or alias change as a deliberate migration: run the
Testing and Production configurations locally with that Xcode version, review new
analyzer and linter diagnostics, and then update all applicable workflows.

For an intentional release, align the project marketing version and root
`RELEASE` marker, then run
`ruby Tools/check-release-version.rb --tag release/<version> --action archive`
with the actual tag. See [release engineering](release-engineering.md).

The structure contract also pins each project configuration to its matching
xcconfig and disabled merging; the development and production bundle namespaces; platform plist, entitlement, and synchronized-folder
ownership; the shared schemes and explicit plans listed above; and exclusive
plan ownership of test-target membership. It also requires each
localization-catalog embedding phase to run first in its hosted-test target,
preserving the ordering introduced to avoid a cycle with the former KitchenKit
re-export signing step. Treat a contract failure as a reviewable project change, not
as a reason to weaken the checker until the project happens to pass.

Keep cloud scripts short, deterministic, and limited to environment preparation
so build, test, Analyze, and Archive behavior remains visible in Xcode's schemes.

## Earlier platform validation

The completed platform-27 migration, dynamic-linkage investigation, native-test
results, and their limitations are retained through the
[history index](history.md#platform-27-and-release-validation). They describe
those candidates, not fresh acceptance of the current checkout.
