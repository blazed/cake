---
name: conventional-commits
description: "Draft Conventional Commits messages and PR titles. Use when creating commits or when Conventional Commits/semantic-release is required."
metadata:
  topic: Conventional Commits
  keywords: ["commit", "message", "conventional", "changelog", "version", "release", "git"]
  related: [jj-core, jj-todo]
---

# Conventional Commits (v1.0.0)

Produce consistent commit messages that parse into changelogs and drive semantic versioning.

## When Writing Commits

Use Conventional Commits by default unless the user or repository specifies
another convention. In JJ repositories, the message is a revision description
written with `jj describe` (see `jj-core`); apply this skill when finalizing a
description. Do not apply it to `[task:*]` task descriptions unless explicitly
requested; see `jj-todo` for landing those revisions as Conventional Commits.

Collect what changed, the scope/module, whether it is user-facing, and any
issue IDs. Default to a subject without a body. Include applicable trailers
whether or not there is a body. Add a body only when essential
context cannot fit in the header, such as a non-obvious rationale, a significant
trade-off, or migration instructions. Keep it brief; do not restate the header
or summarize the diff.

PR titles use the same `type(scope): description` header without body or
footers.

Add footers when required by the repository or needed for the message (for
example `Refs:` or `Closes:`). Include a `Signed-off-by: Name <email>` trailer
for commits you author in repositories the user controls, even when there is no
body; omit it for automated dependency/bot commits, and in third-party
repositories add it only when DCO sign-off is required. Use the user's
configured commit identity for new sign-offs. Preserve existing sign-offs
without duplication. Never add a sign-off on another author's behalf.
In JJ, check `jj config get templates.commit_trailers` before adding one
manually. If configured to sign off automatically, let JJ do it. Verify the
stored description, especially after `jj revert`, and add a required sign-off
only if missing. A sign-off is a DCO attestation, not cryptographic signing (`jj sign`).

## Format

```
type(scope): description

[optional body]

[optional footers]
```

Rules: header on one line; scope is optional in the spec, but prefer including it when there is a clear component/module. Separate sections with blank lines. Add `!` before `:` for breaking changes (e.g., `feat(api)!: remove v1`).

## Choosing the Type

**User-facing changes:**

- `feat`: new user-visible behavior — new CLI flags, UI components, API endpoints
- `fix`: corrected behavior — fixes crashes, handles edge cases, corrects output

**Maintenance:**

- `refactor`: structure change without behavior change — renaming, extracting utilities
- `perf`: performance improvement — faster algorithms, reduced allocations
- `chore`: general maintenance — dead code removal, tooling updates
- `style`: formatting only — whitespace, line breaks, layout; no behavior change
- `test`: test-only changes — test files, fixtures, snapshots
- `build`: build system — `package.json`, `Cargo.toml`, `flake.nix`, bundler config
- `ci`: CI/CD pipelines — GitHub Actions, deployment scripts
- `docs`: documentation files only — `.md`, `.txt`. Code comments use the type matching the actual code change.

**Reverts:**

- `revert`: undo a previous commit — `revert: <original header>`
- By default, `jj revert` generates `Revert "<subject>"` with a `This reverts commit <hash>.` body; if the subject is not already conventional, rewrite it to `revert: <original subject>` and keep the commit reference in the body.

When unsure: new user behavior → `feat`, corrected behavior → `fix`, otherwise → `chore` or a more specific maintenance type.

## Writing the Description

Use imperative mood ("add" not "added" or "adds"), be specific, and avoid generic words like "stuff" or "changes". Keep the subject short — aim for 72 characters or fewer, with no trailing period.

```
✅ feat(auth): add passwordless login
✅ fix(api): handle empty pagination cursor
❌ docs(agent): add behavioral guidelines and core principles  (too vague)
✅ docs(agent): add rules for dead code removal, build verification, security  (specific)
```

## Breaking Changes

Mark in the header with `!`:

```
feat(api)!: remove deprecated v1 endpoints
```

Add a `BREAKING CHANGE:` footer when the break needs an explanation or
migration instructions; it may be combined with `!`:

```
feat(api)!: remove deprecated v1 endpoints

BREAKING CHANGE: /v1/* endpoints are removed; migrate to /v2/*.
```

## Semantic Versioning Mapping

- `fix` → patch
- `feat` → minor
- Any breaking change (`!` or `BREAKING CHANGE:`) → major
