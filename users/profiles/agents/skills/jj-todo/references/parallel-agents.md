# Isolated Pi Workers with JJ Workspaces

Read-only reviews do not need this workflow or separate workspaces. Supply the
same diff to each reviewer. For concurrent inspection follow `jj-core`'s
snapshot-free rules. The approval and isolation below apply to writers.

> **Pi only.** Each Edxeth agent definition must set its own workspace `cwd`; the `subagent` tool cannot override it. Other agents' Git worktree isolation is not a substitute for JJ workspaces.

Get explicit approval for delegated writes, parallel execution if applicable,
and cleanup. The coordinator prepares each workspace **before** launching its
worker. Never start a worker in the coordinator checkout and ask it to relocate.

Use the same preparation for one worker. Run multiple workers only when the
approved tasks are independent, their edits and generated artifacts do not
overlap, and parallelism is worth the workspace and integration overhead.

## Why Isolation Is Mandatory

Agents sharing a workspace compete for the same working-copy revision (`@`). Even unrelated edits can be snapshotted into the wrong task. A JJ workspace gives each worker its own `@` while sharing repository history.

A workspace prevents working-copy collisions; it does not prevent merge conflicts between tasks that touch overlapping content.

## 1. Plan the DAG First

Create the common foundation, independent task revisions, and any integration task before spawning workers. Use `jj_todo create` for ordinary task revisions. Use the CLI helper fallback when constructing a multi-parent merge task; see [CLI workflow](cli-workflow.md).

Verify that every worker task is `todo`, has only completed task ancestors, and has precise acceptance criteria.

## 2. Create Named Workspaces

From the coordinator checkout, prepare each task sequentially. Set `$task` to
its full, ready change ID. Confirm no other workspace is editing it. On hosts
with `agent-ws`, use the prepare-only command, **not** `agent-ws new pi`:

```nu
let ws = (agent-ws prepare feature-a --revision $task | from json)
jj -R $ws.path edit $task
jj -R $ws.path workspace root
jj -R $ws.path log -G -r @ -T change_id
```

`--revision` selects the **parent** of a fresh working copy, not the revision
to edit. The JSON reports `name`, absolute `path`, `parent` (commit ID), and
`changeId` (initial child). The explicit `edit` selects the pre-created task.
Verify the printed root and change ID match `$ws.path` and `$task`; stop on
any error or mismatch. Never reuse an existing directory on failure. Without
`agent-ws`, use `jj workspace add --name feature-a -r $task <absolute-sibling-path>`
and perform the same edit and checks there.

Preparation does not launch Pi, enable direnv or inject host memory settings.
Do not automatically trust `.envrc` or project-local Pi configuration.
Before spawning, review each workspace's project instructions. Keep `trust-project`
disabled (`--no-approve`); do not bypass this with `flags`. Trust-gated project
settings and extensions may be omitted. Stop if the task depends on resources the
child cannot load.

## 3. Define and Launch One Worker per Workspace

Create a uniquely named agent file in the parent's `.pi/agents/` directory for
each worker. Copy the configured global `worker.md` definition so its model
allowlist, instructions, and lifecycle settings are preserved; change its
`name` and set `cwd` to the verified absolute path (example below):

```yaml
name: feature-a-worker
cwd: /absolute/path/project-feature-a
```

Use only a trusted, ignored project path, never a symlink or an existing file.
Do not overwrite global definitions or commit temporary routing files. If the
path is not ignored, stop and ask before adding a local exclusion.

Edxeth reads definitions again at launch, but the roster shown to Pi refreshes
on session start or `/reload`. If the new names are not listed, ask the user to
`/reload` after preparing all definitions. Confirm each exact name before launch;
never substitute the global `worker` (it inherits the coordinator's directory).

Launch the named definitions with `subagent`. For multiple workers, use its
`children` array. Every child needs a machine `name` (lower-kebab, 2–4 words),
a human `title`, an `agent` definition name, and a self-contained `task`:

```json
{
  "children": [
    {
      "name": "feature-a-worker",
      "title": "Implement feature A task",
      "agent": "feature-a-worker",
      "task": "Implement JJ task <change-id>. Read its full description, confirm this workspace edits that revision, mark it wip, satisfy every acceptance criterion, validate, then on success mark review, report the resulting full commit ID, changed files and checks, and stop. Do not publish or launch more agents. Use caller_ping if blocked."
    },
    {
      "name": "feature-b-worker",
      "title": "Implement feature B task",
      "agent": "feature-b-worker",
      "task": "Confirm your workspace root and that @ is <other-change-id>. Read the specification, mark it wip, implement and validate. On success mark review, report the resulting full commit ID, changed files and checks, and stop. Do not publish or launch more agents. Use caller_ping if blocked."
    }
  ]
}
```

Add one entry per approved independent task. Do not pass Nico's `cwd`, `action`,
or `worktree` arguments: Edxeth does not expose them. Do not enable Edxeth's
`llm-as-a-verifier` mode here; it manages Git worktrees and applies staged changes
outside the JJ task workflow.

Workers open an interactive terminal and normally auto-exit. If the operator
interrupts or sends input, wait for the worker to finish before review or cleanup;
`/auto-exit` in the child re-enables automatic exit on the next completion.
Keep the worker count small and justified. Never mutate a running worker's workspace.

## 4. Monitor Without Competing

Record each returned run ID and session-file path. Completion arrives through the
tool result or a parent notification, depending on launch mode. Do not use Nico's
`bg_wait` or `subagent({ action: "status" })` API.

Use `subagent_kill({ id })` to stop a worker and
`subagent_resume({ sessionFile, task })` to continue a saved child. A child's
`caller_ping` ends its process; answer by resuming its session, not by assuming
it is still waiting in memory. In the terminal, `/subagents` shows the fleet.

After launching, continue only with work that cannot affect worker workspaces or
shared task history.

From the main workspace, use read-only inspection:

```nu
jj --ignore-working-copy workspace list
jj --ignore-working-copy log -r 'description(substring:"[task:")'
```

Use `fresh: false` for `jj_todo` list and check actions. Treat a child's claim of completion as a report, not proof; inspect its revision and validation output.

## 5. Review the Idle Workspace

Wait for the worker to stop at `[task:review]`. As coordinator, verify the
workspace root, task change ID and flag. With exclusive access, snapshot the
worker workspace and compare the full commit ID with the worker's report.
Use the ID **after** the flag change, not the stable change ID, to pin the diff:

```nu
jj -R $ws.path log -G -r @ -T 'change_id ++ " " ++ description.first_line()'
let reviewed = (jj -R $ws.path log -G -r @ -T commit_id)
let pinned = ('commit_id(' + $reviewed + ')')
jj --ignore-working-copy diff -r $pinned
```

Keep the workspace idle. Give the independent reviewer the verified absolute
path, commit ID, redacted diff, specification, acceptance criteria and checks.
Use absolute paths under that root for in-scope file reads, not the coordinator
checkout. No extra workspace, shell, snapshots or edits. Request missing context
rather than inspecting secrets. For an explicitly requested dual review, send
the same brief to both reviewers in parallel.

After all reviewers finish, verify findings against source and rerun the
commit ID query with a fresh snapshot before acting. If the ID differs, the
review is stale: investigate, revalidate and review the new commit. If fixes
are needed, resume the original worker within the approved scope to mark `wip`,
fix, validate and return to `review`. Repeat with a fresh pin.

Only after review and validation pass, preview `done` with `rev` set to the
full task change ID. Require `resolvedRevision.commitId` to equal `$reviewed`
before applying. The flag change itself rewrites the commit: verify only the
flag changed and use the returned revision for subsequent checks.

## 6. Integrate and Clean Up

After every worker has settled:

1. Verify each task revision contains only its intended changes.
2. Confirm flags and validation; correct status only with the normal dry-run workflow.
3. Inspect the integration revision for conflicts if merging parallel tasks.
4. Resolve conflicts in the integration task, not by rewriting completed worker tasks without review.
5. With approval, remove only the temporary routing files you created once no resume is needed. Verify each workspace and preserve all work, including ignored files, before cleanup.

For approved removal, `agent-ws rm feature-a` both forgets the workspace and
deletes its directory. Never force it past a refusal. To forget registration
**without deleting files**, use the following instead:

```nu
jj workspace forget feature-a feature-b feature-c
```

Deleting the workspace directories is a separate filesystem operation. Reconfirm their paths and user intent before removal; never use a broad glob or an unverified `rm -rf`.

## Failure Handling

- **Worker edited the wrong task:** stop that worker and report; do not silently move its changes.
- **Two tasks touched the same file:** expect an integration conflict and review both intents.
- **Worker is blocked:** leave an accurate `blocked`, `standby`, `untested`, or `review` flag and report why.
- **Workspace disappeared:** inspect `jj workspace list` and repository operations before recreating anything.
- **Agent did not reply:** completion is delivered through Pi's native notifications; inspect run status rather than spawning a duplicate worker immediately.

## Safety Rules

- Never run parallel workers in the same workspace.
- Never assign a `draft` task.
- Never let workers publish, push, or perform broad recovery operations.
- Never clean workspaces until workers have settled and revisions are verified.
- Prefer sequential work whenever independence is uncertain.

## References

- `jj help workspace`
- [CLI workflow](cli-workflow.md)
- The `jj-core` skill for graph inspection and recovery
- [Edxeth documentation](https://github.com/edxeth/pi-subagents#agent-definitions) for agent files and lifecycle controls
