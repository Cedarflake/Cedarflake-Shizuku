# Repository layout

This layout follows Ame's feature ownership while retaining Flutter's tool conventions.
The [architecture decision](../architecture/0001-flutter-application-boundaries.md) owns dependencies.

## Application source

| Path | Owner |
| --- | --- |
| `lib/main.dart` | Application entrypoint |
| `lib/app/activation` | Desktop launch arguments and their application handoff |
| `lib/app/appearance` | Host accent color source |
| `lib/app/bootstrap` | Production composition, startup and joined shutdown |
| `lib/app/desktop` | Tray, taskbar and desktop command integration |
| `lib/app/*.dart` | Cross-feature playback selections and song details |
| `linux`, `macos`, `windows` | Flutter platform runners and native window integration |
| `hook/build.dart`, `native/posix_file.c` | Host-compiled POSIX file operations consumed by the file adapters |
| `lib/audio` | Shared identity, supported inputs, local file exchange, metadata readers and bounded artwork processing |
| `lib/app/presentation` | Application shell, theme, notifications and shared visual primitives |
| `lib/app/window` | Host window contracts, platform integration and native drag regions |
| `lib/features/<feature>/domain` | Product values and invariants |
| `lib/features/<feature>/application` | Use cases, state owners and external ports |
| `lib/features/<feature>/adapters` | Concrete external implementations and type mapping |
| `lib/features/<feature>/presentation` | Pages, widgets and view-only coordination |
| `lib/l10n` | Flutter ARB resources and generated localizations |
| `test` | Behavioral tests mirroring their source owners |
| `test/architecture` | Dependency rules across source owners and examples that exercise those checks |
| `integration_test` | Device-backed workflows and private support |
| `tool` | Recurring contributor and CI command entrypoints |
| `docs` | Requirements, decisions, delivery plan and contributor guidance |

The table is a placement contract, not a checklist of directories to create. Small features may
keep cohesive files directly in their owning layer. Introduce subdirectories when collaborators
have a clear shared responsibility; avoid generic `utils`, `helpers` and `services` dumping grounds.

Flutter platform directories appear only for supported targets. If a Rust core is admitted, use
`rust/src/{domain,application,ports,adapters,api}` and keep generated Dart bindings under
`lib/src/rust`. Generated output follows its generator's conventions and is not edited by hand.

## Feature subdirectories

Group related files within an established layer. Keep the controller or session that coordinates
several groups at the layer root. A small feature can keep its current flat layout.

| Layer | Library | Playback |
| --- | --- | --- |
| Application | `ports`, `browsing`, `collections`, `synchronization` | `ports`, `audio`, `listening`, `timing` |
| Adapters | `catalog`, `files`, `scanning` | `analysis`, `desktop`, `files`, `mix`, `mpv`, `preferences` |
| Presentation | `pages`, `dialogs`, `widgets`, `motion` | `pages`, `widgets`, `motion` |

Use `ports` for contracts with external capabilities. Keep presentation queries and commands
beside the workflows that implement them. Place a screen and its view coordination in `pages`,
modal interactions in `dialogs`, reusable feature controls in `widgets` and view transitions in
`motion`. Keep a page's private helpers with it when they have no independent responsibility.
The [dependency rules](../architecture/0001-flutter-application-boundaries.md#dependency-direction)
apply at every depth.

## Test ownership and naming

Place an executable Dart suite under the source area that owns the behavior. Use
`<subject>_test.dart` for one cohesive owner or `<subject>_<scenario>_test.dart` when the
scenario has a separate failure or setup boundary. Use lower snake case. Name each case for
the action or condition and its observable outcome.

- Mirror the relevant layer under `test/features/<feature>/{domain,application,adapters,presentation}`.
  For example, queue navigation belongs to `playback/application`, while dragging the visible
  queue belongs to `playback/presentation`. Select the layer by the behavior under test, even
  when a controller test uses a widget clock or a real temporary database. Tests mirror the
  owning layer and need not repeat every source subdirectory.
- Mirror shared audio work under `test/audio` and host responsibilities under `test/app`.
  Use `test/app/bootstrap` for wiring, restoration and shutdown across features. A scenario
  spanning features follows the workflow owner, such as the library-to-playback binding.
- Keep device-backed workflows in `integration_test`. Preserve their public entrypoints
  when extracting setup or private steps into `integration_test/support`.
- Keep a single suite's helpers private. When another suite needs the same fixture, move it to
  the nearest shared `support` directory. Use `test/support` for cross-feature or shared device
  fixtures and `test/fixtures` for small redistributable inputs. Name reusable files by purpose,
  such as `player_fixture.dart` or `fake_playback_backend.dart`. Only executable suites use
  `_test.dart`. Never import another suite to reuse helpers.
- Keep tests of patched packages with their package. The root verification commands include
  the relevant package test directories.

One source file can have several scenario suites. A coherent workflow can exercise several
classes together. Split unrelated behavior before adding to an existing suite. Avoid one
file per assertion, arbitrary line limits and empty layer directories.

## Tools and local material

Use descriptive ownership prefixes for recurring scripts and CI workflows: `quality_`,
`integration_`, `performance_`, `release_` or `bridge_`. Prefer a direct standard tool command
until a wrapper has an actual shared invariant to own.

Local media collections, prototype tooling, migration records and downloaded tools are excluded
from the application and Git. Keep data fixtures small and redistributable; tests must not depend
on a particular developer's music collection.

Build outputs, package caches, virtual environments, catalogs and logs remain ignored.
Do not create placeholder directories or commit `.gitkeep` files to reproduce this planned tree.
