# Verification and toolchain workflow

Status: binding verification requirements under [AGENTS.md](../../AGENTS.md)

## Select useful evidence

Match checks to the changed responsibility and an actual failure they can detect:

| Change | Useful check |
| --- | --- |
| Domain or workflow policy | Observable decisions at meaningful success and failure boundaries |
| Persistence or source adapter | Small real fixtures for transactions, identity, permissions and recovery |
| Async resource lifetime | Cancellation, supersession, cleanup and rejected stale publication |
| User interaction | Real entry, action, result, keyboard access and return path |
| Production composition | Start with the production bindings, exercise the workflow, retire it and reopen the isolated state |
| Documentation | Relative links, routing, encoding and whitespace |

Reuse existing coverage before creating another fixture or harness. Expected outcomes come from
requirements or independently known fixtures, not from duplicating the implementation in a test.
Mocks control collaborators; they do not establish real storage, audio-device or platform behavior.

Pure wording, icons, font weights, colors, spacing and static alignment are temporary visual checks.
Do not freeze them in permanent source-text tests, goldens or CI. Retain tests for actual behavior,
accessibility, clipping/hit testing, scrolling, data safety and state transitions. A wording-only edit
must not fail an unrelated behavior test.

Use explicit synchronization rather than arbitrary sleeps. Keep fixture data, execution time and
cleanup bounded. Diagnose a failing check before weakening or deleting it.

### Test changes

Follow [test ownership and naming](repository-layout.md#test-ownership-and-naming). Identify the
specific regression a new case detects. Extend an existing case or input table when the same
operation, failure boundary and recovery apply. Keep distinct checks for storage rollback,
source preservation, races and shutdown. Before retiring a case, identify the surviving
coverage or the requirement that changed. Remove helpers with their last consumer.

For composition checks, use the production assembly with an isolated catalog. Replace only the
external capabilities the test needs to control. Register cleanup as each resource is acquired
and await retirement before deleting scratch data. A focused widget fixture may provide a
smaller set of collaborators when the check concerns only the interaction.

For a suite move or split, compare discovered scenarios before and after, including generated
cases. Check affected imports and run the moved suites and callers of changed fixtures. Update
the [development commands](#running-from-source) and [Windows workflow](../../.github/workflows/quality.yml)
together when discovery changes. Keep temporary inventories outside the repository.

## Local execution

Before Flutter work, inspect the selected SDK, lockfiles, available disk space and existing
task-owned processes. Once the runnable application is created, pin the SDK and dependencies in
tracked configuration and use that selection consistently in development and CI.

Use Flutter and Dart from the same SDK; local installation paths belong in environment/local
configuration. Run selected builds and tests serially. Do not remove SDK locks or kill unrelated
processes to recover a stalled command. A wrapper is justified when there is a recurring lock or
ownership invariant, not solely to rename a standard command.

Use isolated, ignored scratch data for destructive or failure-injection checks. Do not start playback,
scan private collections, change audio devices or mutate real media as a side effect of routine
automated checks. An explicitly requested real-device workflow retains its authorized scope.

### Running from source

CI and [FVM](https://fvm.app/documentation/getting-started/installation) read
the same [Flutter pin](../../.fvmrc). On Windows, install Visual Studio with
Desktop development with C++. The first build downloads and verifies the pinned
mpv and BPM libraries from the upstream releases.

After cloning or pulling a new Flutter pin, run these commands from the repository root.
The first command links the selected SDK at `.fvm/flutter_sdk` for VS Code. FVM leaves
dependency resolution to the explicit lockfile check.

```powershell
fvm use
fvm flutter --version
fvm flutter pub get --enforce-lockfile
fvm flutter gen-l10n
```

For everyday use, run `fvm flutter run -d windows`. Use `fvm dart` for Dart commands.
With the [matching SDK](../architecture/0002-windows-foundation.md#decision) already
on `PATH`, you can skip `fvm use` and omit the `fvm` prefix.

### Windows verification

Run the relevant checks serially from the repository root on an interactive
Windows desktop. Use a scratch directory for the test catalog. Keep original
music outside it and use disposable fixture copies for tag writes.

```powershell
fvm dart format --output=none --set-exit-if-changed lib test integration_test
fvm flutter analyze
fvm flutter test test third_party/mpv_audio_kit/test
pwsh -NoProfile -File tool/windows/test_workflows.ps1 -Scope desktop
fvm flutter build windows --release
```

Run individual widget suites by passing their paths to `fvm flutter test`. The test
commands cover both the application and the patched player's spectrum and
disposal, then exercise the desktop and playback recovery workflows.
Add messages and placeholder types to [the Simplified Chinese template](../../lib/l10n/app_zh.arb).
Update the [English](../../lib/l10n/app_en.arb) and [Japanese](../../lib/l10n/app_ja.arb)
translations in the same change, preserving placeholder names. Run `fvm flutter gen-l10n`
and commit the generated files. Check all three languages at narrow widths.
See the [Windows foundation](../architecture/0002-windows-foundation.md)
for the SDK and UI decisions.

### Windows accessibility

Run `pwsh -NoProfile -File tool/windows/test_workflows.ps1` on a Windows desktop
with the project SDK and dependencies ready. The [runner](../../tool/windows/test_workflows.ps1)
sets a temporary profile for the test process, checks the exit code and rejects
`Failed to update ui::AXTree` in the output even when Dart exits successfully.
Use `-Scope hosted` for all non-tray suites with timed null audio, or `-Scope desktop`
for the complete interactive pass.

- Use [DesktopSemanticsBinding](../../test/support/desktop_semantics_binding.dart)
  in affected widget suites when a change moves controls between parents, joins
  semantics or adds a portal. Drive actual hover, open, Escape and keyboard
  re-entry. The binding checks each incremental traversal against retained nodes,
  including descendants removed during reparenting.
- [Windows accessibility integration](../../integration_test/windows_accessibility_test.dart)
  activates the bridge through [AccessibleObjectFromWindow](https://learn.microsoft.com/windows/win32/api/oleacc/nf-oleacc-accessibleobjectfromwindow)
  and walks [AccessibleChildren](https://learn.microsoft.com/windows/win32/api/oleacc/nf-oleacc-accessiblechildren)
  on the test window. Require the newly available actions and check that closed
  surfaces retire. The reader is linked only into the Debug integration runner.
  The catalog, playback and window sizes are fixtures. Native window placement,
  audio output and spoken feedback need [separate qualification](../plans/r9-reliability-and-release.md#windows-accessibility-qualification).

Cover changes by the kind of subtree they move or replace, not by waiting for a
specific node number in a runtime log:

| Semantic transition | Native regression route |
| --- | --- |
| Shared artwork, route motion and resizing | Open a recently added album from Home with and without the queue; return to Home; resize with the queue open and switch favorite albums. |
| Menus, tooltips and dialogs | Open song, folder, queue and playlist actions; dismiss them with Escape and assert a closed menu is absent from the native tree; visit settings choices and dialogs. |
| Retained lists and playback | Scroll virtualized tracks, move a recent row while playing, and exercise playback loading and buffering states. |
| Reparented shell controls | Move between inline and compact controls, queue, now playing, fullscreen and mini-player. |

Include an in-flight frame when exercising rapid reversals or subtree changes;
do not validate only the final settled hierarchy. A passing matrix covers the
listed routes and fixture sizes, not every native host or interaction order.

### Linux and macOS

For Ubuntu 24.04 x64 or Apple silicon Macs, use the same
[project setup](#running-from-source). Follow the Flutter [Linux](https://docs.flutter.dev/platform-integration/linux/setup)
or [macOS](https://docs.flutter.dev/platform-integration/macos/setup) setup guide.
Linux also needs the GTK 3, X11 and Xi development packages. macOS requires Xcode.
Start with `fvm flutter run -d linux` or `fvm flutter run -d macos`. On macOS, select music folders
inside the app to restore access on subsequent launches.

## Checks after the application scaffold exists

Use the pinned SDK for formatting, static analysis and affected behavioral tests. The usual Flutter
entrypoints are `dart format`, `flutter analyze` and `flutter test`; select existing paths and
required device options rather than copying a command for an absent directory.

Run the root and patched audio package suites together. Run Windows integration tests separately
on a Windows desktop. Select the directory for a full pass so a new entrypoint is discovered.
Use a process-local scratch data directory for instance isolation. The full run requires
an interactive shell with a tray and an available output device. Keep application volume at
zero. Check audible output and headset behavior separately when required.

### Architecture checks

Run the [dependency suite](../../test/architecture/dependency_boundaries_test.dart) after
changing layer dependencies, public application operations or source layout.

```powershell
fvm flutter test --no-pub -j 1 test/architecture/dependency_boundaries_test.dart
```

The suite parses Dart directives under `lib`, including relative and package paths, conditional
branches, exports and parts. It checks [dependency direction](../architecture/0001-flutter-application-boundaries.md#dependency-direction)
and reports cycles, excluding the generated localization imports from cycle detection.
It also checks explicit public field and return types on concrete application classes for
exposed storage and engine ports. Review inferred types, aliases and behavior at the call site.
When changing a rule, include an example that fails if the rule stops working.

For source moves, compare resolved destinations and executable changes separately. Exercise
the affected workflows, including cancellation, navigation and resource cleanup where applicable.

### Hosted Quality checks

[Quality](../../.github/workflows/quality.yml) checks pushes to `main` and pull requests.
Pull requests compare the base with the tested merge commit. A push compares the previous
and current tips, including every commit in the push. Moves count as a deletion and an
addition. Newer revisions cancel superseded checks on the same pull request.

[Selection rules](../../tool/quality_scope.ps1) combine the checks for all changed paths.
Every run checks the policy and the packaged legal documents. With a comparison base it
also checks whitespace and changed Markdown, including the release notes size limit.

| Change | Additional checks |
| --- | --- |
| Root guides, legal documents, Markdown and images under `docs/` | No Flutter or packaging jobs |
| App or feature presentation, localization | Windows formatting, analysis, architecture checks, app tests, feature presentation suites and [native accessibility](#windows-accessibility) |
| Individual host tests | Windows formatting, analysis and the changed suites. Shared helpers, fixtures or deleted suites select both host test roots |
| A desktop runner or the corresponding native mpv plugin | Full checks for that platform |
| Shared code, dependencies, integration tests, workflows, unknown paths or no usable diff | All three desktop platforms |

Use **Run workflow** on **Quality** to force a full run. From the repository root,
run `pwsh -NoProfile -File tool/quality_scope_test.ps1` to check selection locally.

Hosted Windows CI discovers tracked integration suites except `desktop_flow_test.dart`,
which needs the Explorer tray, global shortcuts and system media controls. The playback
suite accepts `--dart-define=SHIZUKU_TEST_NULL_AUDIO=true` to select mpv's timed null driver
on a runner without an audio endpoint. It still exercises native decoding, queue transitions,
timing and recovery. Keep the flag in the test entrypoint and the normal output failure path
intact. Run affected tray and device checks on an interactive Windows desktop before delivery.

The Linux x64 and macOS Apple silicon jobs build the Release app, check the
patched decoder, mixer, tag editor and catalog on temporary files, then run
`integration_test/playback_flow_test.dart` with timed null audio. Use a session
bus and Xvfb on headless Linux. The Linux test uses `gdbus` to read the
runner's MPRIS position and request a relative seek while paused. macOS uses generated WAV files inside the
sandbox and reads the repository fixtures in host-side tests. The hosted
launch check starts the production entrypoint with a fresh catalog. The
candidate check compares license files and verifies the DEB or DMG locally.
The [packager](../../tool/desktop_candidate.sh) checks that Flutter collected the app
license. It ships [LICENSE](../../LICENSE), [EULA.md](../../EULA.md) and
[SECURITY.md](../../SECURITY.md) together in `data/licenses` in the Windows ZIP,
`/usr/share/doc/shizuku` in the DEB and `Licenses` on the macOS disk image.
Test physical outputs, global commands, desktop file handoff, bookmarks after
relaunch, installation, upgrade and uninstall on their actual target systems.

UI changes follow the [UI integration checks](#ui-integration-checks). Use Profile/Release evidence
for performance claims; Debug timing alone is not a performance baseline.

Add CI with the first executable workflow. Use minimal token permissions, pinned actions and
redistributable fixtures. Do not expose local media or credentials to pull-request jobs.
Inspect results for the submitted revision before authorized merge/publication.

## Flutter SDK upgrades

Apply these checks when changing the pinned Flutter SDK or Windows UI thread policy.
Keep ordinary changes on the [existing check selection](#hosted-quality-checks).

1. Compare the candidate with the accepted build on the same machine, display and
   isolated catalog. Use the same media and actions. Check Flutter, Dart and engine
   revisions, dependency resolution and relevant upstream fixes or deprecations.
   A matching baseline run or existing build is sufficient. No second SDK is required.
2. To select a candidate, run `fvm use <version>` with an exact release in the
   repository root. Keep [the pin](../../.fvmrc), package constraints, lockfile and
   [Windows foundation](../architecture/0002-windows-foundation.md) in sync. Require
   [Quality](../../.github/workflows/quality.yml) on the candidate revision for Windows,
   Linux and macOS. The Windows runner alone selects the Windows checks.
3. On Windows, compare the [selected thread policy](../architecture/0002-windows-foundation.md)
   and the SDK default when both are available. Exercise the original failure in Debug
   and assess responsiveness in Profile or Release. With continuous wave motion, try
   repeated search menu clicks, typing, long seeks in both directions, queue toggles,
   switching away and back, minimize/restore, close and paused recovery.
   Enter and leave mini and fullscreen. Check intermediate frames of the artwork,
   metadata and progress bar after the native resize, including reduced motion.
   Repeat page and window transitions with crossfade on and off. Verify continuous
   output and compare elapsed playback with wall time away from track boundaries.
   Include real mouse and keyboard input through the native window. Widget tests inject
   events downstream of the Windows queue.
4. Run the [Windows accessibility checks](#windows-accessibility), then repeat under
   accessibility load with semantics active. Check that the focused
   control, elapsed time and seek actions remain available, including after navigation.
   Compare input latency, frame timing and semantics cost. If delays appear, use a
   bounded [upstream event-loop reproduction](https://github.com/flutter/flutter/issues/173843)
   to distinguish engine scheduling from app work.

Do not accept missed releases, delayed bursts of clicks, lost activation, skipped
transitions, audio dropouts, broken accessibility or a reproducible responsiveness
regression. Resolve failures and repeat the affected checks. Summarize the comparison
and any untested environment in the change review. Switch back to the SDK default
only when it meets the same criteria.

## UI integration checks

Apply the [component selection rules](../../AGENTS.md#6-flutter-presentation-and-product-wording)
and the affected [interaction contract](../product/interaction.md). For new or materially changed
component patterns, inspect the smallest affected composition in its actual page early, before
replicating it or completing broad integration. Simple adjustments can combine this with final
interaction verification; no separate demo application, permanent harness or duplicate build is required.

Judge proportions and available space together with adjacent controls. Select relevant states such
as hover, press, keyboard focus, disabled/loading, narrow windows, text scaling and long music metadata.
Inspect the actual result against the accepted layout; passing compilation or a behavior test does
not establish visual suitability. Correct evident mismatches within accepted scope before delivery.

Verify the affected user action through the real application owner. For seek changes, check drag
preview, release, position feedback and keyboard operation; for transport or queue changes, check
play/pause, track replacement and relevant supersession; for navigation, check playback continuity
and return focus. Volume and lyric changes use their own state and interaction paths. Select only
cases affected by the change, preserve the local-execution safety rules, and reuse valid results.
Keep permanent tests for behavior and lifetime; visual tuning follows the temporary-check policy above.

## Alpha and beta releases

1. On `main`, set the version in [pubspec.yaml](../../pubspec.yaml) and the display
   version in [Shizuku licenses](../../lib/app/presentation/shizuku_licenses.dart).
   For example, `0.1.0-beta.1+5` displays as `0.1.0-beta.1`. Commit the matching
   [release notes](../releases/README.md) and push to `main`.
2. With publication authorized, open [Actions → Release](https://github.com/Cedarflake/Cedarflake-Shizuku/actions/workflows/release.yml)
   and choose **Run workflow** on `main`. There are no inputs. Start a fresh
   dispatch after a change to `main` so the run reads the new commit.

The [publisher](../../tool/publish_alpha.ps1) reads the tag and notes from
the selected commit. For a published tag it updates only the release body,
skipping the write if the notes already match. This works after build
artifacts expire. To correct the current version's notes, push the edited
file and run **Release** again without changing the version.

For a new tag, the publisher waits for **Quality** on that exact commit and
uses its Windows MSI, portable ZIP, full update package, update index,
unsigned MSIX and preview manifest, Ubuntu DEB and macOS DMG. A version bump in `pubspec.yaml`
selects all three. If the latest commit received only scoped checks or the
three-day artifacts expired, run **Quality** manually on that `main` commit
before **Release**. A notes-only update to a published tag still needs no packages.
The publisher checks the source archive, generates SHA-256 checksums and
checks all ten uploaded assets before publishing the draft as a prerelease.
The publisher takes the unsigned MSIX and its manifest from the separate
`test-msix-windows` artifact. It checks the same source, build, run attempt and
payload as the other Windows packages, plus the preview identity and digest.
Keep this optional test package out of the in-app update index.
Run `./tool/publish_alpha.ps1` without `-Publish` for a read-only release
preflight. This downloads the existing CI artifacts into a fresh directory.
A retry for the same commit fills missing draft assets. A digest mismatch
stops publication and leaves existing attachments intact.

Keep the pinned libmpv source archive with its matching binaries. For the same
native revision the script can reuse the archive from Alpha 1. When changing
the native release, collect and verify the sources and build scripts specified
by its per-platform license inventory, update the pins and check the replacement
library before distribution. Keep private media and test catalogs out of packages.

### Windows upgrade checks

[Windows update ownership](../architecture/0007-windows-updates.md) describes
routing and build identity. Build a Release, then run `bash tool/desktop_candidate.sh`
in Git Bash with x64 PowerShell 7.3+, Windows SDK 10.0.26100.0, .NET 8, 7-Zip
and network access for the pinned tools. The Windows entrypoint invokes WiX
7.0.0 with the project's [binary license acceptance](https://github.com/wixtoolset/wix/blob/v7.0.0/OSMFEULA.txt).
Use that entrypoint only when authorized to accept those terms.

- Use the original Alpha 1 ZIP to create a disposable library. Close it normally,
  extract the new ZIP to a different writable directory and launch the top-level
  executable. Check the same tracks, favorite, playlist, queue and paused position.
  Alpha 1 cannot initiate an in-app update.
- For two portable builds, serve fixtures through the test transport. Keep the
  release host fixed in production. Check notice, explicit download, cancellation,
  integrity rejection, explicit restart and the running application's stamp.
  An invalid package must leave the previous build runnable with the same data.
- Run [the installer check](../../tool/windows/integration_installers.ps1) in an elevated
  disposable Windows 11 Sandbox with the [x64 VC++ runtime](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)
  installed in the guest. Adding the CRT directory to the test process's
  `PATH` alone does not cover [packaged DLL resolution](https://learn.microsoft.com/windows/win32/dlls/dynamic-link-library-search-order#standard-search-order-for-packaged-apps).
  Pass `-Baseline` and
  `-Candidate` directories each containing the matching MSI and unsigned MSIX,
  a fresh `-Results` directory and `-Launch`. Use `-MsiOnly` or `-MsixOnly`
  to rerun one route in a fresh guest. Verify clean install, upgrade,
  rejection of downgrade, exit, uninstall and retention of application data.
  The first pair may be made from the original Alpha 1 binaries as a fixture.
  It must never be published as an official Alpha 1 installer.
- A local build records its local state. Only the matching clean Quality run
  can supply the public update index. Never trust a local manifest as permission
  to distribute or install a build.

## Stage implementation plan

Before implementing a roadmap stage, write or update its scoped plan under `docs/plans`. Include
the intended complete outcome, dependencies, explicit scope, implementation sequence, affected
owners, meaningful acceptance scenarios and exit criteria. Resolve the next stage's concrete
choices when it becomes active rather than expanding the entire roadmap into implementation steps.

After context recovery, recover the latest task instructions and corrections, read the active
stage plan and acceptance record, and inspect the working diff before continuing. Reuse completed
work and applicable checks; report new progress rather than repeating a previous delivery.

## Stage exit review

Before advancing to the next roadmap stage:

1. Check each exit condition against the integrated implementation and record the actual result.
2. Operate the affected entry, success, failure/retry, cancellation, return and shutdown paths.
   Include keyboard/focus, resizing, text scale and reduced motion when the stage changes UI.
3. Review async ownership and data integrity, including superseded operations and unavailable media.
4. Resolve crashes, data loss, blocked primary actions, misleading completion, broken navigation
   and other major experience or interaction defects. Recheck the affected path after repair.
5. Keep necessary measurements and unresolved minor limitations in the stage's acceptance owner.
   An unverified required capability keeps the stage open; a later stage cannot hide that gap.

The roadmap records stage status. Acceptance records distinguish executed checks, source/API
inspection, mocked checks and checks awaiting a real supported environment.

## Stop and deliver

Reuse applicable successful checks while inputs remain unchanged. Re-run affected checks for a
reproduced failure, meaningful source/toolchain change or missing evidence. Do not repeatedly run
an entire suite for a new commit, context resumption or an unrelated document change.

Report completed behavior and actual checks, with any remaining limitations. Do not label a workflow
complete based only on source existence, compilation, screenshots or a mocked demonstration.
