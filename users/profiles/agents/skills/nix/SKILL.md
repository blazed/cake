---
name: nix
description: "Run temporary tools, evaluate Nix, debug derivations, and work with flakes. Use for nixpkgs, flake setup and input updates, builds, checks, and devShells."
metadata:
  related: [nh]
---

# Nix and flakes

Follow the repository's build and validation recipes first. Use `nh` for system
or Home Manager activation and generation cleanup. Temporary shells are not
sandboxes: inspect unfamiliar apps, hooks, scripts and formatters before running.

## Temporary tools and evaluation

```nu
nix run nixpkgs#hello
nix shell nixpkgs#ripgrep --command rg --version
nix eval nixpkgs#hello.name
nix eval --file ./default.nix
nix search nixpkgs ripgrep
```

## Flakes

- Do not create or change `flake.lock` without an explicit lock or dependency
  update request. Use `--no-write-lock-file` for routine work.
- Git-backed flakes normally exclude untracked files. Verify the source includes
  new files. Check for private and ignored files before using `path:.`: they
  could be copied to the Nix store.
- Use `--command` with `nix develop` in scripts and headless environments.
  For validation, avoid creating a result link unless a later step needs it.

```nu
nix flake show --no-write-lock-file .
nix flake metadata --no-write-lock-file .
nix eval --no-write-lock-file .#packages.x86_64-linux.default.name
nix build --no-write-lock-file --no-link .#packageName
nix flake check --no-write-lock-file .
nix run --no-write-lock-file .#appName
nix develop --no-write-lock-file . --command make build
```

For new projects, use `nix flake init` in an existing directory or `nix flake
new <name>` in a new one. For approved lock changes, use `nix flake lock` to
fill missing entries, `nix flake update <input>` for a named input, or
`nix flake update` for all inputs. Review the lock diff; never edit it by hand.

## Debugging and formatting

- Use `nix log <derivation>` for build failures and `nix why-depends` to trace
  dependency chains. `--no-substitute` disables substitutes, not remote builders.
- For a new fixed-output fetcher, use `hash = "";` and inspect the build's
  `got:` hash after verifying the source and revision. Use `nix hash` for local
  files, paths and format conversions.
- `nix fmt --no-write-lock-file` may edit files. Verify the configured formatter's
  check-only mode before using it for validation.
