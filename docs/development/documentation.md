# Documentation ownership

Status: binding writing and ownership requirements under [AGENTS.md](../../AGENTS.md)

| Content | Canonical owner |
| --- | --- |
| Durable engineering rules and precedence | `AGENTS.md` |
| Delivery order, priorities, dependencies and exit conditions | `docs/roadmap.md` |
| Stable product behavior and interaction decisions | `docs/product` |
| Accepted technical choices and replacement boundaries | `docs/architecture` |
| Detailed steps for a scoped, roadmap-linked outcome | `docs/plans` |
| Reusable acceptance procedures and necessary measured evidence | `docs/acceptance` |
| Contributor workflows and repository organization | `docs/development` |
| User-facing changes and release guidance | `docs/releases` |

Give each requirement one owner. Link to it from entry documents instead of copying it.
Create a document only when it answers a real recurring question or owns an active decision.
A directory designation does not require an empty index, template or placeholder file.

Use plain language and concrete operations. Keep rules distinct from observations and unresolved
questions. Commands must state their prerequisites and refer to actual tools; do not document an
imaginary quality wrapper or a build command for a scaffold that does not exist.

ADRs contain status, context, drivers, alternatives, decision, consequences and validation/replacement
strategy. They do not track implementation progress. Plans cannot override accepted decisions or
maintain a second delivery-status table.

Keep machine paths, credentials, environment inventories, raw logs and one-time migration records
in ignored local material. Use repository-relative paths for development instructions and logical
names for external fixtures.

Replace obsolete active text in its owner. Delete completed temporary plans and investigations once
their useful requirements have been incorporated; do not accumulate an archive of work diaries.
Keep old evidence only when a current decision or qualification still needs it.

For document changes, check local links and anchors, UTF-8, line endings and whitespace.
Walk the affected reading route from `AGENTS.md` to its owner. A documentation change alone does not
justify another product build or runtime test.
