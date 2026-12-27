#!/usr/bin/env bash
# Run from the repository root: bash tests/charge-limit.sh
set -euo pipefail

unit=$(nix build --impure --no-write-lock-file --no-link --print-out-paths \
  '.#nixosConfigurations.amelia.config.systemd.units."charge-limit.service".unit')
script=$(sed -n 's/^ExecStart=\(.*\) reset$/\1/p' "$unit/charge-limit.service")
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/BAT1" "$root/ACAD"
sed "s|/sys/class/power_supply|$root|g" "$script" > "$root/limit"
threshold=$root/BAT1/charge_control_end_threshold
online=$root/ACAD/online

echo 1 > "$online"
echo 100 > "$threshold"
check() {
  bash "$root/limit" "$1"
  [[ $(<"$threshold") == "$2" ]]
}
check reset 80
check toggle 100
check toggle 80
check toggle 100
echo 0 > "$online"
check reset 80
check toggle 80
