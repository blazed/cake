---
name: nh
description: "Switch NixOS/Home Manager configs with nh — cleaner interface for builds, switches, and garbage collection. Use when running os/home switch or pruning old generations."
metadata:
  related: [nix, nix-flake]
  keywords: ["switch", "home-switch", "nixos", "home-manager", "generation", "prune", "nh"]
---

# nh (Nix Helper)

Cleaner interface for Nix operations — builds, switches, and garbage collection with readable output.

## Before Running nh

- Read the repository's `AGENTS.md`, `Justfile`, or equivalent source of truth first; prefer its recipes when they differ from this generic reference.
- Run state-changing commands (`switch`, `test`, `boot`, `--update`, rollback, or cleanup) only when the user explicitly requests that operation.
- Use `build` for validation. `--dry` previews actions; it does not verify a build. Unless lock changes were also requested, pass `--no-write-lock-file` to every flake-based nh command. Never use `--ask` in a headless run.

## Switching Configuration

Build and activate a configuration:

```nu
nh os switch --no-write-lock-file .  # Build, activate, and set boot default
nh os test --no-write-lock-file .    # Activate temporarily
nh os build --no-write-lock-file .   # Build only
nh os boot --no-write-lock-file .    # Set boot default without activating
```

Home Manager:

```nu
nh home switch --no-write-lock-file .  # Build and activate Home Manager
nh home build --no-write-lock-file .   # Build only
```

macOS with nix-darwin:

```nu
nh darwin switch --no-write-lock-file .  # Build and activate nix-darwin
```

Pass the intended flake explicitly; `NH_FLAKE` and target-specific settings can select a different source. Use `path:` only after checking for ignored or private files.

## Maintenance & Cleanup

Clean the Nix store and old generations:

```nu
nh clean all --keep-since 7d  # Keep at least 7 days of generations
nh clean user --keep 5        # Keep at least 5 user generations
nh clean all                  # Full garbage collection
```

## Searching & Updating

Search available packages:

```nu
nh search ripgrep             # Search by name or description
```

Update flake inputs before building:

```nu
nh os switch --update .  # Update inputs, then build and switch
```

## Common Options

- `--dry` — show what would happen without making changes
- `--ask` — ask for confirmation (avoid in headless/automated scripts)
