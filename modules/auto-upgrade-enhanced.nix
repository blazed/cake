{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.system.autoUpgrade;
  dateType = types.strMatching "[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])";
in
{
  options = {
    system.autoUpgrade = {
      freeze = mkOption {
        default = null;
        type = types.nullOr (
          types.submodule {
            options = {
              from = mkOption {
                type = dateType;
                description = "First local date to skip upgrades (YYYY-MM-DD).";
              };
              until = mkOption {
                type = dateType;
                description = "First local date to resume upgrades (YYYY-MM-DD).";
              };
            };
          }
        );
        description = "Skip nixos-upgrade during this date range, or null for no freeze.";
      };

      enableSentinel = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to enable a sentinel file signaling when a reboot is needed.
          If enabled, instead of rebooting a file is created in <literal>/var/run/reboot-required</literal>
          which can be used by external tooling to reboot the machine at a proper
          time.
          Must be used together with setting the option <option>system.autoUpgrade.allowReboot</option>
          to true.
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.freeze == null || cfg.freeze.from < cfg.freeze.until;
        message = "system.autoUpgrade.freeze.from must be earlier than freeze.until";
      }
    ];

    systemd.services.nixos-upgrade = {
      serviceConfig.ExecCondition = mkIf (cfg.freeze != null) (
        pkgs.writeShellScript "outside-upgrade-freeze" ''
          today=$(date +%F) || exit 255
          [[ $today < ${cfg.freeze.from} || ! $today < ${cfg.freeze.until} ]]
        ''
      );

      script = mkIf (cfg.enableSentinel && cfg.allowReboot) (
        let
          nixos-rebuild = "${config.system.build.nixos-rebuild}/bin/nixos-rebuild";
          readlink = "${pkgs.coreutils}/bin/readlink";
          upgradeFlag = optional (cfg.channel == null) "--upgrade";
        in
        lib.mkForce ''
          ${nixos-rebuild} boot ${toString (cfg.flags ++ upgradeFlag)}
          booted="$(${readlink} /run/booted-system/{initrd,kernel,kernel-modules})"
          built="$(${readlink} /nix/var/nix/profiles/system/{initrd,kernel,kernel-modules})"
          if [ "''${booted}" = "''${built}" ]; then
            ${nixos-rebuild} switch ${toString cfg.flags}
          else
            ## signal that a reboot is needed
            touch /var/run/reboot-required
          fi
        ''
      );
    };
  };
}
