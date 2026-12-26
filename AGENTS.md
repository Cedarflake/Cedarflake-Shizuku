# Cedarflake Shizuku Agent Contract

Status: binding repository instructions

## 1. Purpose and document ownership

This contract owns durable engineering, architecture, dependency, data-safety, verification and Git
rules. Keep temporary experiments, task status and local machine details outside it.

[docs/roadmap.md](docs/roadmap.md) is the sole delivery plan. Read it before new or resumed material
work, then read the owners for the affected scope:

- [Architecture](docs/architecture/0001-flutter-application-boundaries.md): Flutter selection,
  dependency direction, composition and resource ownership.
- [Repository layout](docs/development/repository-layout.md): source, test and document placement.
- [Verification](docs/development/verification.md): test value, toolchain execution and delivery checks.
- [Documentation](docs/development/documentation.md): writing, ownership and removal of obsolete records.

These linked requirements continue this contract within their stated scope. Stable product behavior
belongs in `docs/product`, accepted decisions in `docs/architecture`, scoped execution in
`docs/plans`, and reusable verification procedures or necessary evidence in `docs/acceptance`.
Create these owners when they have actual content; do not populate placeholder documents.

## 2. Project context and precedence

Shizuku uses Flutter for its application interface and follows Cedarflake Ame's engineering model.
The application owns its workflows, user decisions and presentation; external capabilities sit
behind replaceable adapters. The local music and artwork collection is development material,
not a feature specification, application implementation or redistributable asset bundle.

Precedence: current explicit user instructions, this contract, accepted architecture decisions,
repository tooling, active plans, then general conventions. An Ame document does not automatically
become a Shizuku requirement: applicable rules must have an owner in this repository.

Before changing code, inspect Git state and relevant source, preserve unrelated edits, and identify
the smallest complete outcome. Current instructions, source and applicable evidence establish status.

### 2.1 Recovery before replying or continuing

After context compaction or resumption, retrieve this task's recent original user messages together
with the corresponding assistant replies before the first user-facing response, including a progress
update, and before work beyond recovery reads. Use the available conversation-history tool or original
session log. Reading this contract, a plan, memory or a compacted summary alone does not fulfill this step.

Reconcile the recovered conversation internally:

1. Identify the latest user request, subsequent corrections, accepted decisions and rejected approaches.
2. Read both progress replies and final answers to distinguish unanswered questions from questions
   already answered. A retained user message is not automatically a pending question.
3. Separate completed work, work still running and remaining authorized work. Check relevant current
   state where needed without repeating valid verification or restarting completed tasks.
4. Answer a new request if one exists; otherwise resume the unfinished work. Do not re-answer an old
   question, re-confirm an accepted choice or repeat an earlier status solely because context was reset.

Keep this reconciliation internal rather than sending a recovery recap. Carry the answered/pending
boundary and the next unfinished action into subsequent handoffs or compaction summaries, together
with the active constraints. Such summaries remain discovery aids, not substitutes for original replies.

If original history cannot be retrieved, state the specific gap without claiming it was read.
Clarify only a missing decision that materially affects the next action; do not routinely ask the user
to repeat an already answered question.

## 3. Scope and delivery

- Complete implementation, affected text, meaningful verification and necessary documentation as
  one maintainable outcome. Avoid unrelated redesign, framework replacement or speculative features.
- Diagnose failures at the owning boundary. Retries, loading states and exception suppression cannot
  substitute for repairing the cause.
- Check existing context before resolving unclear requirements, visual styles or interactions. If
  uncertainty remains, ask a specific question and wait for the answer before implementing the
  affected part. Do not fill the gap with an assumed preference or additional behavior. Apply
  confirmed decisions without asking again; resolve routine technical details within those decisions.
- Distinguish requests for discussion or explanation from instructions to modify code or documents.
  An assistant proposal or an unanswered question does not establish an accepted requirement.
  Continue previously authorized work only within its agreed scope, respecting an explicit pause.
- Use independent, bounded delegation when it saves time or improves review. Default to one delegate;
  do not duplicate investigations, fan out routine reviews or delegate nested task chains.
- Give a workflow and each resource one explicit owner. Split a growing controller at a real policy
  or lifetime boundary before adding unrelated responsibilities. Do not replace it with forwarding
  fragments or a generic service registry.
- Reuse valid checks for unchanged behavior. Repeat or broaden them only for changed inputs,
  reproduced failures, missing coverage or an explicit request.
- Keep user communication concrete: changed behavior, observed results, remaining impact and the
  next useful action. Engineering artifacts and product copy do not use conversational personas.

## 4. Architecture and asynchronous work

Follow the [architecture decision](docs/architecture/0001-flutter-application-boundaries.md).
Keep domain rules, application workflows, external adapters and presentation responsibilities
separate. Widgets cannot own source scanning, persistence policy, playback-engine lifetime or SQL.
Give a workflow that survives navigation an application owner. Invoke named operations from pages,
dialogs and desktop controls. Keep mutable stores and raw file ports behind that owner. Import a
feature's adapters only from its own adapters or production composition. Give shared capabilities
a feature-independent owner and keep native window regions in `lib/app/window`.

Expose typed operations, progress and failures. Bound queues, concurrent work, memory, decoded media
and result windows. Avoid synchronous media work on the Flutter UI isolate. Long-running operations
need applicable cancellation, retry-safe application boundaries and explicit terminal states.

Every subscription, timer, decoder, player, database handle and worker has a discoverable lifetime
owner. Dispose or join owned resources on success, failure, cancellation and shutdown. Superseded
requests cannot publish stale results. Do not hold transactions or shared locks across slow media,
filesystem or network operations.

Use ports for real external capabilities or replacement pressure. Internal pure functions do not
need interfaces solely for symmetry. Keep engine-specific types and errors inside their adapters.
A future native bridge remains a thin translation boundary, not a second policy layer.

## 5. Media, persistence and licensing

- Playback, browsing and indexing preserve original media. Tag editing, moves, deletion and other
  source writes require authorization for that action and current-state revalidation.
- Keep derived caches separate from durable favorites, playlists, preferences and history.
  Cache cleanup cannot discard user decisions.
- Do not duplicate an entire source collection as a prerequisite for use. Do not automatically
  hydrate cloud-only placeholders or perform unbounded recursive scans.
- Use transactions for multi-record invariants. Adopt forward migrations with meaningful migration
  checks when persistent schemas exist; do not invent compatibility with an unshipped format.
- Keep caches, catalogs, downloaded tools and generated outputs outside source folders. Local paths,
  account identities and credentials stay in ignored local configuration.
- For new audio, metadata, storage or Windows capabilities, check the admitted engine/plugin and
  existing adapter before writing a replacement. Evaluate a maintained specialized dependency for
  a verified gap; keep playback and library policy application-owned. An integration defect needs
  diagnosis before backend replacement.
- Review dependency licenses, maintenance, APIs, packaging, resource limits and failure behavior
  before admission. Pin admitted versions and preserve required notices.
- Local possession of music, artwork, game data or third-party source does not grant redistribution.
  Admit only appropriately licensed assets. Existing local collections and extraction tools remain
  excluded from Git and release packages.
- Before destructive cleanup, resolve exact paths, verify the intended scope and reject unsafe
  reparse traversal. Never delete through broad globs or unresolved variables.

## 6. Flutter presentation and product wording

Use the admitted `material_ui` components and shared theme. Start from the affected music workflow
and its [interaction specification](docs/product/interaction.md), accepted sketch and owning ADR.
Keep browsing, transport controls, now-playing content and supporting panels consistent with those
owners; visual references do not authorize new playback, queue or navigation behavior.

Before selecting or materially changing a component or variant, read its official documentation
and example, then check the installed version's API/source, effective defaults and required opt-ins.
For a new component choice or custom extension, briefly identify the component/version, supported
configuration and any verified capability gap before implementation. Link the relevant evidence;
"documentation reviewed" alone does not establish suitability. Reuse valid findings for unchanged
components. Ordinary parameter tuning needs no separate report or approval within accepted scope.
If an example is inaccessible, name the evidence gap and use available official API/source without
claiming the example was inspected.

Prefer existing project and library components, supported theme/layout parameters, ordinary
composition, and documented extension points, in that order. This is a reuse priority, not a
requirement to build and discard each option. Normal layout composition needs no capability-gap
justification. A replacement control or custom behavior needs a verified unmet requirement; explain
its boundary before implementation and record lasting technical decisions in the owning ADR.

Default visual dimensions are a starting point. Fit the accepted player density and proportions
through supported parameters, considering track, handle, icon, typography and surrounding space
together. Keep adequate hit areas and accessible focus cues when reducing visible dimensions.
Do not equate component reuse with fixed default pixels, or a visual mismatch with a need to replace
the control. Preserve built-in pointer/keyboard input, focus, semantics, state effects and motion
where they meet the accepted behavior. Extend only the missing capability through the component's
public extension points; a custom track does not require custom Slider input or value indicators.

Use Material guidance for component behavior and Windows guidance for host integration. Confirm
suitability in the actual affected page before spreading a new pattern across the player, following
[UI integration checks](docs/development/verification.md#ui-integration-checks). Keep feature widgets
with their feature; shared primitives cannot depend on playback or library policy.

Motion communicates continuity: preserve displayed positions during interruption, respect reduced
motion, and avoid per-frame unbounded layout, decoding or I/O. Preserve existing valid content during
refresh where appropriate; report completion only after the operation has actually completed.

Write copy around the current action, its impact and available recovery. Use stable product terms,
specific verbs and structured errors mapped at presentation. Localize interface strings through the
chosen Flutter localization mechanism; preserve original file names, paths and user-entered metadata.
Supported languages and navigation belong to product requirements, not assumptions imported from Ame.

## 7. Tooling and implementation style

Read and write text as UTF-8. Repository configuration owns formatting. Dart uses `snake_case`
files, `PascalCase` types, `camelCase` members, `dart format` and the admitted analyzer rules.

Use [the project SDK](docs/development/verification.md#running-from-source) through `fvm flutter`
and `fvm dart` when FVM is installed. Keep machine paths out of tracked configuration.
Run local builds and tests serially. Preserve SDK locks and limit process cleanup to proven
task-owned descendants. Do not install another SDK or
terminate unrelated processes to bypass a toolchain problem.
Before adopting a new Flutter SDK or changing the Windows UI thread policy, follow the
[SDK regression checks](docs/development/verification.md#flutter-sdk-upgrades).

Use `uv` for Python tooling and `pnpm` if JavaScript tooling is introduced. Prefer native PowerShell
file operations with literal paths on Windows. Scripts need an actual recurring workflow; one-time
diagnostics stay in ignored scratch storage.

If Rust is admitted, domain/application code remains independent of Flutter and generated bridges.
Use stable Rust, structured errors, bounded work and explicit cancellation. Document any required
`unsafe` boundary and its safety invariants; run rustfmt and Clippy for affected code.

Comments explain decisions, non-obvious constraints and invariants. Avoid restating code or recording
conversations. Do not introduce empty abstractions or source files solely to satisfy a directory tree.

## 8. Verification and completion

Before adding, moving or removing tests, follow [test ownership and naming](docs/development/repository-layout.md#test-ownership-and-naming)
and the [verification workflow](docs/development/verification.md#select-useful-evidence).
Keep discovery, shared fixtures and production composition aligned with those owners.
For changes to layer dependencies, public operations or source layout, run the
[architecture checks](docs/development/verification.md#architecture-checks) and exercise the
affected workflows. Update the owning decision and its checks together for a new dependency direction.
Protect observable behavior, durable data and lifecycle boundaries. Pure wording, icon, spacing and
color checks are temporary delivery checks, not permanent source-string or screenshot assertions.

A workflow is complete when its actual entry, operation, result, recovery and resource retirement
work together. Compilation, fixtures and screenshots alone do not establish a complete interaction.
Report source changes, test results and observed application behavior distinctly. Before claiming
that a visible issue is fixed, confirm that the running application loaded the change and inspect
that interaction. Report remaining limitations accurately. Documentation-only changes use
proportionate document checks.

## 9. Git and publication

- Inspect status before editing. Stage explicit owned files, review the staged diff and run
  `git diff --cached --check`. Preserve concurrent and unrelated changes.
- Small cohesive changes stay on the current appropriate branch. Use `codex/<topic>` for broad
  cross-layer, schema, infrastructure or independently reversible changes unless the user directs
  otherwise. Avoid branches created solely for routine documentation or visual tuning.
- Prepare and publish releases directly on `main`, including version changes, screenshots,
  release notes and packaging workflow updates. Do not create a release branch. Publication
  still requires explicit user authorization.
- Use English Conventional Commits with summaries of at most 20 words. Commit the complete owned
  outcome after applicable verification.
- When an authorized remote exists, ordinary task delivery includes pushing the owned change and
  checking applicable CI unless instructed otherwise. Creating a remote repository, merging,
  publishing releases and changing access require explicit authorization.
- Never rewrite history, discard unrelated changes or delete branches without the applicable user
  authorization. A local initial commit does not authorize external publication.
- An authorized merge includes deleting the completed task branch locally and on its configured
  remote unless the user asks to retain it. Before cleanup, verify that the target contains its
  commits and that no unmerged work or active worktree still needs the branch. Use safe deletion;
  no separate confirmation is needed for this post-merge cleanup.
- Keep source media, proprietary assets, secrets, models, caches, catalogs, local environments and
  build outputs out of Git. Do not force-add an ignored asset to make a check pass.
- PR descriptions neutrally describe current modifications and their purpose. Keep diagnostics,
  audit narratives and CI logs in their proper owners; do not turn descriptions into work diaries.
