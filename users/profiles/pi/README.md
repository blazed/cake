# Personal Pi project memory

The Home Manager profile installs `pi-memory-init`. From any directory inside a
Git repository (including a colocated JJ repository), run:

```nu
pi-memory-init my-project
```

Choose a distinct bank name for each project. The default API origin is
`https://hindsight-api.tailef5cf.ts.net`; override it with `--server https://host`.
The helper uses tailnet access, not an API token, and requires the API rather
than the Hindsight UI endpoint.

The helper:

- Creates the bank only if absent, leaving existing bank settings untouched.
- Verifies recall through the REST API without adding placeholder memories.
- Adds a project `.pi/mcp.json` connection exposing only `retain`, `recall`, and
  `reflect` through codemode, preserving unrelated MCP settings.
- Creates `.pi/APPEND_SYSTEM.md` with automatic relevant recall and approval-based
  writes. Existing instructions are kept unchanged: add the policy yourself if
  needed. Pi's project append file takes precedence over its global append file.
- Adds the two exact paths to the repository's local Git exclude file before
  writing them. Nothing is committed or added to a shared `.gitignore`.

Reruns are safe. Conflicting Hindsight URLs/tool exposure, tracked configuration,
and symlinked project configuration are refused rather than overwritten. If
recall fails after bank creation, the empty bank remains; fix the service and
rerun. The helper does not delete banks or memories.

Start Pi in the repository root, trust the project configuration, then use
`/reload` and `/mcp` to verify the MCP connection. REST recall verification does
not test Pi's project trust or MCP transport. Banks are context separation, not
access-control boundaries; tailnet clients permitted to access the API can
access other banks too.

## Host Pi workers

Run `pi-memory-init` once in the default checkout. Start workers as usual from
that checkout or a sibling JJ workspace:

```nu
agent-ws new pi my-investigation
```

For both new and existing workspaces, `agent-ws` checks for the default
checkout's private, Git-ignored `.pi/mcp.json`. In a trusted Pi session it
registers the same bank **in memory**, exposing only `recall` and `reflect`.
No worker configuration files are written. Headers, other servers and the
coordinator's prompt are not copied. Use `/mcp` inside the worker to inspect
this session-only registration; `pi mcp list` only sees file-based servers.
If the worker or user already defines `hindsight`, the extension blocks its
tool calls rather than silently using a different bank. Resolve the conflict
before relaunching. Ordinary Pi, other agents and jailed launches are unchanged.

Workers report candidate lessons to the coordinator, who retains them only
with explicit approval. The Pi tool restriction is **not** API authorization:
a host worker with shell and tailnet access can still contact the API directly.
Use trusted workers only.

### Prepare without launching

For an approved Edxeth worker, the coordinator can create a fresh sibling
workspace without starting an agent, authorizing `.envrc`, or inheriting memory:

```nu
agent-ws prepare auth-refactor --revision @ | from json
```

The revision is the **parent** of the new working copy. The command refuses
existing destinations. Follow the [JJ worker workflow](../agents/skills/jj-todo/references/parallel-agents.md)
to select a task and route the worker to the returned `path`.

## Codex Astra Persistent mode

Select `openai-codex/gpt-6.3-astra` and run `/persistent` to toggle, or
`/persistent on` / `/persistent off` while idle. Switching away from Astra,
reloading or starting another session turns it off. Subagents do not inherit it.

The extension uses Codex's `disabled` effort mapping, a local `clock_curr_time`
tool and the Astra budget instructions from the Codex 0.180 catalog. Each task
starts with a 24-hour deadline. Tool calls and retries share it; the next
request after 12 hours renews the window. The footer shows the remaining time.
This advisory budget can increase subscription usage. It is not a hard timeout
or a scheduler: Pi still stops on a final answer or cancellation. Your ordinary
thinking level is unchanged.

## Command Code

Pi reads the Command Code API key from `/run/agenix/command-code-api-key`
at request time, including in jailed sessions. From the repository root, create
or rotate the secret with the raw API key as the only line:

```nu
cd secrets
agenix -e command-code-api-key.age
```

Include the encrypted file in the flake before rebuilding Amelia, Diana or
Nicolina. If you previously signed in through `pi-commandcode-provider`, use
`/logout` for Command Code before switching. The stored extension login takes
precedence and cannot be used by the native provider. Restart Pi after switching.

The picker and subagent allowlists use the same model list. Check the
[provider catalog](https://api.commandcode.ai/provider/v1/models) for Chat
Completions support and context limits when updating it. Prices are static
estimates; DeepSeek uses off-peak rates.

## Validation

Offline regression tests use temporary colocated JJ repositories and a local
mock HTTP server; they never contact Hindsight:

```nu
python3 users/profiles/pi/memory-init-test.py
nu --no-config-file --ide-check 100 users/profiles/pi/memory-init.nu
nix build --no-write-lock-file --no-link path:.#checks.x86_64-linux.pi-extensions
statix check .
```
