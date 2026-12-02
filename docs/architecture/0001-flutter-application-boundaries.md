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

Use Flutter and Dart for presentation, with Flutter Material 3 components and shared theme ownership.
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

Application constructors receive external capabilities through contracts. Concrete selection stays
in composition. Every player, worker, subscription and storage connection has one close/dispose
owner; stale requests cannot regain publication authority after replacement or disposal.

## Scope of this decision

Flutter, Material 3 and the ownership model are accepted. Exact SDK revisions, state-management
packages, audio engines, Rust integration, database selection and supported platforms require their
own concrete admission when the first workflow is scoped.

Reusing Ame's organization does not import its dependency graph, platform patches, gallery schema,
release credentials or measured performance claims. A native core, if introduced, must remain
independently testable with generated bridge code outside its domain/application boundary.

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
