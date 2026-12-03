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

The [current architecture map](README.md) locates the concrete modules and call paths that apply
these boundaries. This ADR owns the rules rather than an implementation inventory.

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

Within presentation, separate pages and feature widgets when those responsibilities have real
content. Application services belong to their feature's application layer; concrete external
services belong to adapters. Keep common visual primitives in `lib/app/presentation`.

Application constructors receive external capabilities through contracts. Concrete selection stays
in composition. Every player, worker, subscription and storage connection has one close/dispose
owner; stale requests cannot regain publication authority after replacement or disposal.

Place abstractions at credible external or replaceable boundaries such as playback, persistence,
filesystem access and Windows integration. Ordinary internal functions can be called directly.
Widgets use application operations and state; they do not scan folders, issue SQL or own the
playback backend. Run expensive media/library work outside the UI isolate, with bounded work,
cancellation and explicit result ownership.

For scanning and synchronization, adapt Ame's implemented workflows and regression scenarios to
Dart. Music-specific inspection, identities, relationships and persistence remain Shizuku-owned.
The active stage plan owns its reuse and capability checks; the
[candidate registry](../development/dependency-candidates.md) records options for later evaluation.

## Scope of this decision

This ADR establishes Flutter, Dart-owned workflows, Material presentation and feature boundaries.
Subsequent decisions admit the concrete capabilities: [ADR 0002](0002-windows-foundation.md) owns
the Windows target, pinned SDK and shell; [ADR 0003](0003-local-library-storage.md) owns local storage
and inspection; [ADR 0004](0004-basic-playback.md) owns the playback engine. Remaining dependency
options belong to the candidate registry until their relevant stage admits them.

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
