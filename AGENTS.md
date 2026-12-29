# cake: blazed’s NixOS flake

## Choose where to edit

Read nearby files and follow their style. Keep changes small and explicit.

- For one host, edit `hosts/<system>/<name>.nix`. See [host discovery](flake/hosts.nix)
  before adding or renaming a host.
- Group reusable system configuration in `profiles/`. Put low-level, composable
  behavior in `modules/`. Follow the local module argument pattern, separate
  `options` and `config` where applicable, and gate optional config with `lib.mkIf`.
- For flake outputs, start at [flake.nix](flake.nix) and follow imports into
  `flake/`. Use `follows` to deduplicate inputs where practical.

Prefer `lib` helpers when they have a clear equivalent and match nearby code.
Leave `system.stateVersion` unchanged unless the task calls for a migration.
For multi-step work, use `jj-todo` to plan tasks as empty `[task:*]` commits.

## Protect local state

- Leave generated files, caches (`result`, `.direnv/`, `.devenv/`), lock files
  and secrets untouched unless explicitly requested.
- Use Nix tooling for `flake.lock` and agenix for `secrets/*.age`. Never edit
  either by hand. Do not read or expose plaintext under `secrets/` unless
  explicitly required for a local operation.
- Check the [Justfile](Justfile) before running a recipe. `just build` defaults
  to the remote flake; use `just build .` for the local checkout. `just test`
  activates a system configuration. Do not use it for build-only validation.

## Validate the change

Run the narrowest check that exercises the change. Report what passed, what
failed and what you skipped, including why a check was impractical or unsafe.

- **Docs only:** verify links and examples against their sources. No build needed.
- **Host, profile or module:** run `statix check .` and evaluate or build an
  affected host when practical. See [statix.toml](statix.toml) for lint settings.
  Use `deadnix -f .` to check for unused bindings.
- **Integration tests:** find the check for the affected test in
  [flake/checks.nix](flake/checks.nix). For example, to run the router test:

  ```nu
  nix build --no-link .#checks.x86_64-linux.router
  ```

- **Broad flake, package or test changes:** consider `nix flake check --impure`
  for the full suite. Devenv requires `--impure`.

## Edit shared agent skills

Pi and Claude Code share `users/profiles/agents/skills/<name>/SKILL.md`.
Use [writing-for-agents](users/profiles/agents/skills/writing-for-agents/SKILL.md)
when revising instructions or skills.

- Match the frontmatter `name` to the directory. Quote `description` and say
  when to use the skill. Set `disable-model-invocation: true` for manual-only skills.
- Lead with the workflow and local conventions. Link details in `references/`.
  Resolve helpers in `scripts/` relative to the skill directory, not the workspace.
- Fence Nushell examples with `nu`. Avoid agent-specific syntax and hard-coded
  subagent models.
