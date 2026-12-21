---
name: nix-flake
description: "Creates reproducible builds, manages flake inputs, defines devShells, and builds packages with flake.nix. Use when initializing Nix projects, locking dependencies, or running nix build/develop commands."
metadata:
  related: [nix, nh]
  keywords: ["flake", "nix", "build", "devShell", "lock", "reproducible", "init"]
  requires_tools: [bash]
---

# Nix Flakes

Modern Nix project management with hermeticity through `flake.lock`. Every dependency is locked to a specific revision for reproducibility.

## Project Setup

Initialize a new flake:

```nu
nix flake init                    # Basic flake in current directory
nix flake new hello -t templates#hello  # From template
```

Do not create or modify `flake.lock` unless the user explicitly requests a lock operation or dependency update. Use Nix commands rather than editing the lock file by hand.

Manage dependencies:

```nu
nix flake update                  # Update all inputs in flake.lock
nix flake update nixpkgs          # Update specific input only
nix flake lock                    # Lock missing entries without updating
```

## Building & Running

In a Git-backed checkout, `.` normally excludes untracked files. Check that new
files are included. Use `path:.` only when needed and after checking for private
or ignored files: the source can be copied into the Nix store. Do not blindly
run unfamiliar apps, devShell hooks or formatters. Unless a lock change was
explicitly requested, add `--no-write-lock-file`:

```nu
nix build --no-write-lock-file .                  # Build default package
nix build --no-write-lock-file .#packageName      # Build a specific output
nix run --no-write-lock-file .                    # Run the default app
nix run --no-write-lock-file .#appName            # Run a specific app
```

## Development Environments

Run commands inside a devShell:

```nu
nix develop --no-write-lock-file . --command make build
```

The `--command` flag is required in headless environments to avoid interactive mode.

## Inspecting Flakes

```nu
nix flake show --no-write-lock-file .
nix flake metadata --no-write-lock-file .
nix eval --no-write-lock-file .#packages.x86_64-linux.default.name
```

## Basic Flake Structure

```nix
{
  description = "A basic flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      packages.${system}.default = pkgs.hello;
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = [ pkgs.git pkgs.vim ];
      };
    };
}
```

## Best Practices

- Always use `--command` with `nix develop` in scripts and headless environments
- Prefer the repository's documented build/check recipes over these generic examples
