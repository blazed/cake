#!/usr/bin/env bash
# Bump llama-swap and llama.cpp with nix-update against the real flake packages
# (patches included). A bump that fails is reverted with a warning so the rest of
# the update PR can still land.
set -uo pipefail
held=()
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

latest() {
  # releases/latest is unreliable (llama.cpp marks a 0.x release as latest).
  curl -fsS "https://api.github.com/repos/$1/releases?per_page=20" |
    jq -er --arg p "$2" 'first(.[].tag_name | select(test("^\($p)[0-9]+$")) | ltrimstr($p))'
}

skip() {
  cp "$tmp/${1##*/}" "$1" || exit 1
  held+=("$2")
  echo "::warning::$2: update failed, held back (see errors above)"
}

f=packages/llama-swap-patched.nix
cp "$f" "$tmp/" || exit 1
# The parent's patch check needs the UI, so refresh its hashes first.
# Both share version/src. --no-src updates the parent's Go hash without
# triggering nix-update's premature patch check; --build still checks patches.
if ! { v=$(latest mostlygeek/llama-swap v) &&
  nix-update --flake --override-filename "$f" --version "$v" llama-swap-patched.ui &&
  nix-update --flake --override-filename "$f" --version skip --no-src --build llama-swap-patched; }; then
  skip "$f" llama-swap
fi

# A full ROCm build is too heavy here; only check that our patches still apply.
f=packages/llama-cpp-rocm.nix
cp "$f" "$tmp/" || exit 1
if ! { v=$(latest ggml-org/llama.cpp b) &&
  nix-update --flake --override-filename "$f" --version "$v" llama-cpp-rocm &&
  nix build --no-link --impure --expr '
    let
      f = builtins.getFlake (toString ./.);
      p = f.packages.x86_64-linux.llama-cpp-rocm;
    in
    f.inputs.nixpkgs.legacyPackages.x86_64-linux.applyPatches {
      name = "llama-cpp-rocm-patched-src";
      inherit (p) src patches;
      postPatch = p.postPatch or "";
    }'; }; then
  skip "$f" llama.cpp
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "held=${held[*]}" >>"$GITHUB_OUTPUT"
fi
