---
name: jj-core
description: "Guides safe JJ (Jujutsu) version-control work. MUST be used before any jj or git command or history operation in a JJ-backed repository, including status, diff, log, fetch, push, bookmarks, rebases, recovery, and Git interop."
metadata:
  keywords: ["jj", "jujutsu", "git", "revsets", "bookmarks", "history", "fix", "formatting"]
  related: [jj-todo, conventional-commits]
---

# JJ (Jujutsu) Version Control

JJ has no staging area: the working copy is an editable commit (`@`) that is normally snapshotted before each command. Change IDs remain stable across rewrites; commit IDs change with content.

Prefer canonical commands and stable flags. Verify version-sensitive behavior with the installed `jj <command> --help`.

## Mandatory Boundaries

- Prefer `jj` for all version-control operations in JJ-backed repositories.
- Never use mutating `git` commands in a colocated JJ repository; they bypass JJ's operation model. Read-only Git inspection is acceptable when a tool requires it.
- Do not discard, restore, abandon, rebase, squash, split, or publish changes until the intended revisions and affected files are understood.
- Preserve unrelated user changes. Stop and report unexpected conflicts or repository state instead of guessing.
- Quote revsets and filesets in shell commands.

## Core Model

- `@` is the working-copy commit; `@-` is its parent and `@+` its child set.
- Revisions may be rewritten freely while mutable; descendants are rebased automatically.
- Conflicts can exist in commits and do not block most JJ operations.
- Every repository mutation is recorded in the operation log and can usually be inspected or recovered.
- Revsets select revisions, filesets select paths, and templates format output.

## Inspect Before Acting

Use `jj_context` for compact routine inspection when available:

- `summary`: current change, parent, bookmarks, files, conflicts, and recovery operation
- `changes`: status, diffstat, changed files, and conflicts
- `log`: compact log for a focused revset
- `recovery`: current and recent operation IDs

Only the workspace writer should snapshot. For read-only delegation or concurrent
inspection, pass `fresh: false` to inspection tools or use `jj --ignore-working-copy`
with read-only commands. These see the last snapshot, not pending file edits.
Read files directly for live content; ask the writer for a current diff if needed.
The flag does not make mutating commands safe. The examples below assume the
workspace writer unless noted.

```nu
jj status
jj log -r '<revset>'
jj show <rev>
jj evolog -r <rev>
jj diff
jj diff -r <revset>
jj diff -f <from> -t <to>
jj file show -r <rev> <fileset>
```

## Routine Mutations

```nu
jj new <parent>                         # create and edit a child
jj new --no-edit <parent>               # create without moving @
jj edit <rev>                           # switch the working copy
jj describe <rev> -m "message"         # set description
jj describe <rev> --stdin               # read description from stdin
jj bookmark set <name> -r <rev>
jj rebase -r <rev> -o <destination>
jj revert -r <rev> -o <destination>     # apply reverse changes of a revision
```

Use `--no-edit` whenever creating sibling or future task revisions. In scripts, use canonical `describe`, not the optional `desc` alias. Prefer `-r` for revision selection and `-o`/`--onto` over legacy `-d`/`--destination`.

For risky local graph mutations, `--no-integrate-operation` can create an operation without integrating it immediately. It does **not** prevent external side effects such as pushes.

After a mutation, inspect the affected revision or graph before continuing.

## Revsets and Filesets

```nu
::@                                      # ancestors of @
@::                                      # descendants of @
mine()                                   # your revisions
conflicts()                              # revisions with conflicts
description(substring:"text")          # description match
subject(substring:"text")              # first-line match
change_id(prefix)                        # explicit change ID
commit_id(prefix)                        # explicit commit ID
A | B, A & B, A ~ B                     # union, intersection, difference

jj diff src                              # prefix path
jj diff 'glob:"src/*.rs"'              # shell-style glob
jj diff 'file:"src/*"'                 # literal path containing metacharacters
```

A bare symbol must resolve unambiguously. Prefer explicit lookup functions when an ID may collide with a bookmark or tag. Run `jj help -k revsets` or `jj help -k filesets` for the complete grammar.

## Formatting with `jj fix`

Use `jj fix` when configured repository formatters should rewrite files through JJ history. Without `-s`, JJ may use `revsets.fix` or a broad mutable-revision default; always choose the source revset deliberately.

```nu
jj fix -s @
jj fix -s @ 'glob:**/*.nix'
jj fix -s @ --include-unchanged-files <fileset>
jj fix -s @ --all-lines
```

Review rewritten revisions and descendants with `jj op show -p` before continuing. See [command syntax](references/command-syntax.md#jj-fix-config-patterns) for tool configuration.

## Git Interop and Publishing

```nu
jj git fetch
jj git push --bookmark <name>
jj git push --change <rev>
jj bookmark delete <name>
```

Fetch is routine; pushing, deleting remote-tracked bookmarks, cryptographic signing (`jj sign`), and other externally visible operations require an explicit user request or a clearly established release workflow. A commit-message `Signed-off-by` trailer is a DCO convention, not cryptographic signing; see `conventional-commits`.

Since 0.44, `jj git fetch` also fetches tags as `<name>@<remote>` and auto-tracks matching local tags, and `jj git push --all` pushes tags too. Fetched tag targets are immutable (0.45 added untracked remote tags to the default `immutable_heads()`); set `remotes.<name>.fetch-tags = '~*'` to skip tag fetching.

## GitHub Stacked Pull Requests

Keep JJ responsible for local history and publishing. Use `gh stack` only for
GitHub stack relationships and explicitly approved remote operations.

1. Prepare a linear chain of commits with a bookmark at each intended PR boundary.
2. Inspect every revision being published, including ancestors, for conflicts,
   missing descriptions, and private WIP/draft/task commits. Never bypass
   `git.private-commits` with `--allow-private` or a Git push.
3. Push explicitly selected bookmarks with JJ, then create PRs with explicit
   heads and bases. Each upper PR targets the bookmark immediately below it.
4. Link PR numbers in bottom-to-top order:

```nu
jj git push --bookmark blzd/first --bookmark blzd/second

gh pr create --head blzd/first --base main
gh pr create --head blzd/second --base blzd/first

# Replace these with the PR numbers returned above.
gh stack link 1501 1502
```

Do not pass branch names to `gh stack link`: it pushes them through Git, bypassing
JJ's private-commit checks. PR-number arguments avoid that push (do not create
numeric bookmarks that collide with PR numbers). Linking is a remote mutation:
it can create stack relationships and retarget existing PR bases. Obtain the
same publishing authorization as for opening a PR.

For later edits, use JJ to rewrite/rebase and push all affected bookmarks. To add
a layer, create its PR and link the full ordered list of PR numbers again.
Do not use `gh stack init`, `submit`, `push`, `sync`, `rebase`, or checkout/navigation
commands in a JJ workspace; they introduce Git-based local state or bypass JJ
publishing safeguards.

After GitHub rebases a stack or merges its lower layers, `jj git fetch` and inspect
local/remote bookmarks and ancestry before rebasing or pushing again. Remote
rewrites may differ from local revisions; never blindly overwrite them.

Merging an upper PR can merge every layer below it; auto-merge applies to that
whole group too. Confirm the full affected PR list and merge method before an
explicit remote merge such as `gh stack merge <pr-number>`. Permission to push,
link, or open PRs is not permission to merge them.

References: [CLI commands](https://docs.github.com/en/pull-requests/reference/stacked-prs-cli-commands)
and [JJ interoperability](https://docs.github.com/en/pull-requests/reference/use-other-tools-with-stacked-pull-requests).

## Helper Scripts

Scripts are under `scripts/` and use Nushell:

| Script | Purpose |
| --- | --- |
| `jj-show-desc [REV]` | Print the full description only |
| `jj-checkpoint [NAME]` | Record an operation ID before risky work |

For writes, prefer the [preview and verification workflow](references/batch-operations.md) over `jj-desc-transform` and `jj-batch-desc`, which pipe unchecked output directly into `jj describe`.

Invoke the inspection helpers with an absolute path or from the skill directory; do not assume they are on `PATH`.

## Recovery

```nu
jj op log                 # find a known-good operation
jj op show <op-id>        # inspect what an operation changed
jj op restore <op-id>     # restore the whole repository to that operation
jj undo                   # undo the latest operation
jj redo                   # redo an undone operation
jj converge               # combine divergent commits for one change (0.45+)
```

`jj op restore` changes repository history and working-copy state. Confirm the operation ID and user intent before running it. `jj converge` is interactive by default and rewrites divergent commits; inspect `jj log -r 'divergent()'` first.

## References

- [Command syntax](references/command-syntax.md) — flags, command patterns, revsets, filesets, quoting, and `jj fix` configuration
- [Batch operations](references/batch-operations.md) — safe multi-revision description transformations
- Built-in help: `jj help -k revsets`, `jj help -k filesets`, `jj help -k templates`, and each subcommand's `--help`
