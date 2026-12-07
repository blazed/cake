#!/usr/bin/env bash
# Run with: bash tests/update-ai.sh (requires jq; no network or Nix builds).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/packages" "$tmp/base"
cp "$repo"/packages/llama-{swap-patched,cpp-rocm}.nix "$tmp/base/"
# Rollback must preserve pre-existing local edits, not restore a VCS revision.
printf '\n# local edit\n' >> "$tmp/base/llama-swap-patched.nix"
export REAL_CP
REAL_CP=$(command -v cp)

cat > "$tmp/bin/curl" <<'SH'
#!/usr/bin/env bash
[[ "${FAIL:-}" != discovery ]] || exit 1
case "$*" in
  *mostlygeek*) echo '[{"tag_name":"v999999"}]' ;;
  *) echo '[{"tag_name":"b999999"}]' ;;
esac
SH

cat > "$tmp/bin/nix-update" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == --flake && "$2" == --override-filename ]]
[[ "$4" == --version ]]
if [[ "${!#}" == llama-swap-patched ]]; then
  [[ "$5" == skip && "$6" == --no-src && "$7" == --build ]]
  grep -Fxq llama-swap-patched.ui calls
else
  [[ "$5" == 999999 ]]
fi
printf '%s\n' "${!#}" >> calls
printf 'updated\n' > "$3"
[[ "${FAIL:-}" != "${!#}" && "${FAIL:-}" != both ]]
SH

cat > "$tmp/bin/nix" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == build && "$2" == --no-link && "$3" == --impure && "$4" == --expr ]]
[[ "$5" == *applyPatches* ]]
echo patches >> calls
[[ "${FAIL:-}" != patches ]]
SH

cat > "$tmp/bin/cp" <<'SH'
#!/usr/bin/env bash
if [[ "${FAIL_RESTORE:-}" == 1 && "$2" == packages/* ]]; then
  exit 1
fi
exec "$REAL_CP" "$@"
SH
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
export GITHUB_OUTPUT="$tmp/output"
cd "$tmp"

check() {
  export FAIL="$1"
  cp base/* packages/
  : > "$GITHUB_OUTPUT"
  : > calls
  bash "$repo/scripts/update-ai.sh" > run.log 2>&1
  grep -Fxq "held=$2" "$GITHUB_OUTPUT"
  for package in llama-swap-patched llama-cpp-rocm; do
    if [[ " $3 " == *" $package "* ]]; then
      cmp "base/$package.nix" "packages/$package.nix"
    else
      grep -Fxq updated "packages/$package.nix"
    fi
  done
}

check '' '' ''
grep -Fxq patches calls
check llama-swap-patched.ui llama-swap llama-swap-patched
if grep -Fxq llama-swap-patched calls; then
  echo 'Parent update must not run after a failed UI update' >&2
  exit 1
fi
grep -Fxq patches calls
check llama-swap-patched llama-swap llama-swap-patched
grep -Fxq patches calls
check llama-cpp-rocm llama.cpp llama-cpp-rocm
if grep -Fxq patches calls; then
  echo 'Patch check must not run after a failed llama.cpp update' >&2
  exit 1
fi
check patches llama.cpp llama-cpp-rocm
check both 'llama-swap llama.cpp' 'llama-swap-patched llama-cpp-rocm'
check discovery 'llama-swap llama.cpp' 'llama-swap-patched llama-cpp-rocm'
[[ ! -s calls ]]

# A failed rollback must stop the script rather than allow a broken bump to land.
if FAIL=both FAIL_RESTORE=1 bash "$repo/scripts/update-ai.sh" > run.log 2>&1; then
  echo 'Expected a failed rollback to stop the updater' >&2
  exit 1
fi

# Local invocation does not require GitHub Actions output plumbing.
unset GITHUB_OUTPUT
FAIL='' bash "$repo/scripts/update-ai.sh" > run.log 2>&1

echo 'update-ai checks passed'
