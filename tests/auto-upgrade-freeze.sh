#!/usr/bin/env bash
# Run with: bash tests/auto-upgrade-freeze.sh
set -euo pipefail
cd "$(dirname "$0")/.."
condition=$(nix build --no-write-lock-file --no-link --print-out-paths --impure --expr '
  let
    host = (builtins.getFlake ("path:" + toString ./.)).nixosConfigurations.anja;
    test = host.extendModules {
      modules = [ ({ lib, ... }: {
        system.autoUpgrade.freeze = lib.mkForce {
          from = "2026-12-22";
          until = "2027-01-05";
        };
      }) ];
    };
  in test.config.systemd.services.nixos-upgrade.serviceConfig.ExecCondition
')

check() {
  local today=$1 status=0
  date() { echo "$today"; }
  source "$condition" || status=$?
  [[ $status == "$2" ]] || { echo "$1: expected $2, got $status" >&2; exit 1; }
}

# ExecCondition: 0 runs the upgrade, 1 skips it without failing the unit.
check 2026-12-21 0
check 2026-12-22 1
check 2027-01-04 1
check 2027-01-05 0
