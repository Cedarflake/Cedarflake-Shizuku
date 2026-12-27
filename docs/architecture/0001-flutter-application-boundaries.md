# ADR 0001: Flutter application and feature boundaries

- Status: Accepted
- Date: 2026-12-02

## Context and drivers

Shizuku needs a maintainable application foundation using the Flutter frontend selected for this
project. Cedarflake Ame supplies the engineering model: feature ownership, a clear application
boundary, explicit production composition and Material 3 presentation.

The existing static music page and local asset-processing tools are separate working material.
Their implementation, storage format and navigation do not constrain the application.

## Decision

Use Flutter with Material 3 components and shared theme ownership. Implement presentation, domain
rules and application workflows in Dart, including library scanning, synchronization, playback
sessions and restoration. Reuse specialized audio, metadata and Windows capabilities through
plugins or FFI adapters; Dart owns their orchestration and product policy.

Organize source by feature, then by responsibility:

| Owner | Responsibility and allowed dependencies |
| --- | --- |
| Domain | Pure product values and rules; no Flutter widgets, plugins, storage or bridge imports |
| Application ports | Typed external capability contracts using product-owned values |
| Application | Workflows, request authority and state publication through domain and ports |
| Adapters | Engine, filesystem, database and platform integration, including error/type conversion |
| Presentation | Layout, input, accessibility and view state through named application entrypoints |
| Composition | Select implementations, connect features and establish resource lifetimes |

Use `lib/app/bootstrap` for production assembly and
`lib/features/<feature>` for feature owners. Create only layers that have real content.
Keep a feature's public domain/application contracts explicit and its adapters private.
Shared presentation primitives remain independent of feature policy.

### Dependency direction

The entrypoint delegates to bootstrap. Only bootstrap and a feature's own adapters may import
that feature's concrete adapters. When two adapters need the same operation, give it a shared
owner with no feature dependencies. For example, the catalog and the Windows taskbar both use
[bounded artwork previews](../../lib/audio/artwork_preview.dart). The catalog owns its cache
revision. Flutter's [artwork provider](../../lib/app/presentation/artwork_provider.dart) turns
existing bytes or a preview path into an image source for the requested display size.

Domain code depends on product values, pure libraries and shared audio values. Application code
may use other application contracts, Flutter foundation for observable state and isolates for
bounded work. Views depend on application queries, commands and domain values. They never
import storage ports or obtain them through public controller fields, getters or results.
The same rules apply to conditional imports, exports and library parts.

Keep shared visual primitives independent of feature policy. The app shell composes feature
views and injects the corresponding operations. See the [repository layout](../development/repository-layout.md)
for directory ownership and the [architecture checks](../development/verification.md#architecture-checks)
for enforcement.

### Workflow and resource ownership

Application constructors receive external capabilities through contracts. Concrete selection stays
in composition. Every player, worker, subscription and storage connection has one close/dispose
owner; stale requests cannot regain publication authority after replacement or disposal.

[LibrarySession](../../lib/app/bootstrap/library_session.dart) owns the library controller, player,
queue and the history and resume writers that share the catalog. The host supplies the playback
controller and optional data directory. Each catalog open reconnects both writers. Shutdown
flushes their pending writes before retiring playback and releasing the catalog. The host retains
window, activation and platform media lifetimes.

Place abstractions at credible external or replaceable boundaries such as playback, persistence,
filesystem access and Windows integration. Ordinary internal functions can be called directly.
The owner of a task that survives navigation retains its progress, cancellation authority and
terminal result. A rebuilt view observes the same task. A late response cannot settle its
successor. Keep view-local focus, draft inputs and animation in presentation. Run expensive
media and library work outside the UI isolate.

[LibraryReadModel](../../lib/features/library/application/library_read_model.dart) gives browsing,
collection commands and media exchange access to the same catalog snapshot and indexes.
The [collection operations](../../lib/features/library/application/collections/library_collections.dart)
resolve favorites and playlist selections for both the player and desktop controls.
[TagEditing](../../lib/features/tags/application/tag_edit_controller.dart) validates the selected
recording and starts an edit session. The view disposes that session when its editor closes.

For scanning and synchronization, adapt Ame's implemented workflows and regression scenarios to
Dart. Music-specific inspection, identities, relationships and persistence remain Shizuku-owned.
The active stage plan owns its reuse and capability checks; the
[candidate registry](../development/dependency-candidates.md) records options for later evaluation.

### Theme preference ownership

The settings feature owns `AppThemeMode` and a `ThemeController`; composition creates the controller
before the first application frame and disposes it with the host. Presentation maps this value to
Material's `ThemeMode` and delegates system-brightness updates to `MaterialApp`.
The composition-owned native accent source exposes a `ValueListenable<Color>` to presentation;
its Windows channel transports DWM colorization values and change notifications. A newer change
supersedes an outstanding initial read, and disposal removes the handler and prevents late updates.
AppearanceController persists the accent independently of brightness. The system choice
uses the host seed. For a named palette, presentation derives Material roles from its seed
and applies the selected light and dark surface and ink colors. Changing palettes keeps
the same playback session. The app and system reduced-motion settings combine inclusively.

`ThemePreferenceStore` isolates the existing nativeapi preferences capability. The Windows adapter
stores only the mode name in the Shizuku application scope, closes each short-lived native handle,
and returns rejected writes to the controller. Missing or unrecognized values use System. This
small preference does not belong in the music catalog. Reusing the already packaged native library
avoids a second preference plugin or a custom file format; keep the API behind this port while the
upstream package evolves. Adapter round-trip and controller restore/retry checks protect replacement.

## Scope of this decision

Flutter, Dart-owned application logic, Material 3 and the ownership model apply to all
[desktop targets](../product/overview.md#scope-and-platform). The Linux runner forwards launches
over GApplication and the session bus. The macOS runner accepts local file URLs and restores
security-scoped bookmarks for selected music folders. All runners feed the same bounded
activation channel and temporary playback policy. The shared session owns the catalog
and its playback cursor. Qualify each target architecture in R9.

Reusing Ame's organization does not import its dependency graph, platform patches, gallery schema,
release credentials or measured performance claims. Native plugin/FFI access remains a narrow
capability boundary. Replacing Dart-owned workflows with a Rust application core would require a
new accepted decision and is outside the current implementation direction.

## Alternatives and consequences

Keeping the web implementation would retain its existing runtime and data assumptions, which do
not match the selected Flutter direction. Global widget/service folders would hide feature and
resource ownership as the application grows.

Feature-local layers add some structure but allow engine replacement without rewriting screens.
They must not lead to empty packages, one interface per function or one generic dependency container.

## Validation and replacement

The first runnable workflow must exercise production assembly, its real platform adapter and
resource retirement. Test domain behavior separately from framework interaction, and cover relevant
failure, cancellation and supersession boundaries.

A framework or ownership change requires a superseding ADR with its migration and rollback scope.
Dependency replacement preserves durable user data and the existing application contract.
